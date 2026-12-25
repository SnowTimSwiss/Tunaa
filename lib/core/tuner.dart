import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../native.dart';
import 'music.dart';
import 'pitch.dart';
import 'smart.dart';
import 'tone.dart';

enum ThemeChoice { system, light, dark }

enum Mic { unknown, ask, blocked, starting, listening, failed }

/// The whole app state. Widgets listen for discrete changes; the needle reads
/// [cents] and [level] itself on every frame.
class Tuner extends ChangeNotifier {
  Tuner(this._native, {NoteNaming defaultNaming = NoteNaming.english}) : naming = defaultNaming {
    _native.onMicLost = retryMic;
  }

  final Native _native;

  Future<bool> openLink(String url) => _native.openLink(url);

  /// Within this many cents a string counts as in tune.
  static const inTuneCents = 3.0;
  static const _releaseCents = 5.0;
  static const _goodFramesNeeded = 9; // ~190 ms
  static const minA4 = 415, maxA4 = 466;

  // Settings
  Instrument instrument = Instrument.guitar;
  final Map<Instrument, Tuning> _selected = {for (final i in Instrument.values) i: tunings[i]!.first};
  final Set<Instrument> _hidden = {};
  NoteNaming naming;
  ThemeChoice theme = ThemeChoice.system;
  bool smart = true;
  int a4 = 440;

  // Live state
  Mic mic = Mic.unknown;
  int? lockedString;
  int? activeString;
  double cents = 0;
  double level = 0;
  bool sounding = false;
  bool inTune = false;
  bool playingTone = false;
  final Set<int> tuned = {};

  /// Set after a smart switch, so the user can take it back.
  Instrument? switchedFrom;

  /// Counts up whenever a string locks in / every string is done, for haptics.
  final ValueNotifier<int> stringDone = ValueNotifier(0);
  final ValueNotifier<int> allDone = ValueNotifier(0);

  /// The instruments the user plays. Never empty.
  List<Instrument> get instruments => [
    for (final i in Instrument.values)
      if (!_hidden.contains(i)) i,
  ];

  Tuning get tuning => _selected[instrument]!;
  Tuning tuningOf(Instrument i) => _selected[i]!;
  bool get complete => tuned.length == tuning.strings.length;
  double targetHz(int string) => midiToHz(tuning.strings[string], a4.toDouble());

  PitchDetector? _detector;
  final _smart = SmartSwitcher();
  final _recent = <double>[];
  int _goodFrames = 0, _strayFrames = 0, _quietFrames = 0;
  Timer? _toneTimer, _undoTimer;
  bool _foreground = true;
  int _session = 0;

  // ---- lifecycle ----

  Future<void> loadSettings() async {
    try {
      final s = await _native.load();
      T pick<T extends Enum>(List<T> values, String key, T fallback) =>
          values.firstWhere((v) => v.name == s[key], orElse: () => fallback);
      final hidden = '${s['hidden']}'.split(',');
      _hidden.addAll(Instrument.values.where((i) => hidden.contains(i.name)));
      if (instruments.isEmpty) _hidden.clear();
      instrument = pick(instruments, 'instrument', instruments.first);
      naming = pick(NoteNaming.values, 'naming', naming);
      theme = pick(ThemeChoice.values, 'theme', theme);
      smart = s['smart'] != 'off';
      a4 = (int.tryParse('${s['a4']}') ?? 440).clamp(minA4, maxA4);
      for (final i in Instrument.values) {
        _selected[i] = tuningById(i, s['tuning.${i.name}'] as String?);
      }
    } catch (e) {
      debugPrint('Settings not loaded: $e');
    }
  }

  void _save(String key, String value) {
    _native.save(key, value).catchError((Object e) => debugPrint('Not saved: $e'));
  }

  /// Checks permission and starts listening if already allowed.
  Future<void> resume() async {
    _foreground = true;
    final status = await _native.micStatus();
    if (!_foreground) return;
    if (status == MicPermission.granted) {
      await _listen();
    } else {
      // "blocked" is only certain after asking; offer the normal button first.
      mic = mic == Mic.blocked || status == MicPermission.blocked ? Mic.blocked : Mic.ask;
      notifyListeners();
    }
  }

  Future<void> pause() async {
    _foreground = false;
    _session++;
    _endTone();
    _silence();
    if (mic == Mic.listening || mic == Mic.starting) mic = Mic.unknown;
    notifyListeners();
    await _native.stopPlaying();
    await _native.stop();
  }

  Future<void> askForMic() async {
    if (mic == Mic.blocked) return _native.openSettings();
    final result = await _native.requestMic();
    if (result == MicPermission.granted) return _listen();
    mic = result == MicPermission.blocked ? Mic.blocked : Mic.ask;
    notifyListeners();
  }

  Future<void> _listen() async {
    if (!_foreground || playingTone || mic == Mic.listening || mic == Mic.starting) return;
    mic = Mic.starting;
    _detector = null;
    final session = ++_session;
    final early = <Float32List>[];
    final rate = await _native.start((samples) {
      if (session != _session) return;
      final d = _detector;
      if (d == null) {
        early.add(samples);
      } else {
        d.add(samples, onFrame);
      }
    });
    if (session != _session) return;
    if (rate == null) {
      mic = Mic.failed;
    } else {
      _detector = PitchDetector(rate);
      for (final chunk in early) {
        _detector!.add(chunk, onFrame);
      }
      mic = Mic.listening;
    }
    notifyListeners();
  }

  /// Reopens the microphone after a call, a headset change or a failure.
  Future<void> retryMic() async {
    if (!_foreground || playingTone) return;
    _session++;
    mic = Mic.unknown;
    await resume();
  }

  // ---- hearing ----

  @visibleForTesting
  void onFrame(PitchFrame f) {
    if (playingTone) return;
    // -60 dB .. -10 dB onto 0..1, for the vibrating string.
    final loud = f.hz == null ? 0.0 : ((20 * math.log(f.rms + 1e-9) / math.ln10 + 60) / 50).clamp(0.0, 1.0);
    level += (loud - level) * (loud > level ? 0.6 : 0.12);

    if (smart && lockedString == null && instruments.length > 1) {
      final choice = {for (final i in instruments) i: _selected[i]!};
      final other = _smart.add(f.hz, instrument, choice, a4.toDouble());
      if (other != null) {
        final from = instrument;
        _switchTo(other);
        switchedFrom = from;
        _undoTimer?.cancel();
        _undoTimer = Timer(const Duration(seconds: 6), () {
          switchedFrom = null;
          notifyListeners();
        });
      }
    }

    final match = f.hz == null ? null : matchString(f.hz!, tuning, a4.toDouble(), locked: lockedString);
    if (match == null) return _missed();
    _quietFrames = 0;

    if (match.index != activeString || !sounding) {
      // Ask for a second opinion before jumping to another string mid-note.
      if (sounding && ++_strayFrames < 3) return;
      _strayFrames = 0;
      _recent.clear();
      _goodFrames = 0;
      inTune = false;
      activeString = match.index;
      sounding = true;
      cents = match.cents;
      _recent.add(match.cents);
      notifyListeners();
      return;
    }
    _strayFrames = 0;

    _recent.add(match.cents);
    if (_recent.length > 5) _recent.removeAt(0);
    final sorted = [..._recent]..sort();
    final middle = sorted[sorted.length ~/ 2];
    // Follow big moves at once, glide through small ones.
    final gap = (middle - cents).abs();
    cents += (middle - cents) * (gap > 12 ? 1.0 : 0.25 + gap / 16);

    final good = cents.abs() <= (inTune ? _releaseCents : inTuneCents);
    if (!good) {
      // Real strings wobble: a near miss costs a little, a real one everything.
      _goodFrames = cents.abs() <= _releaseCents ? math.max(0, _goodFrames - 2) : 0;
      if (inTune) {
        inTune = false;
        notifyListeners();
      }
      if (cents.abs() > 10 && _recent.length == 5 && tuned.remove(activeString)) notifyListeners();
      return;
    }
    if (!inTune && ++_goodFrames >= _goodFramesNeeded) {
      inTune = true;
      final wasComplete = complete;
      final isNew = tuned.add(activeString!);
      if (isNew) stringDone.value++;
      if (complete && !wasComplete) allDone.value++;
      notifyListeners();
    }
  }

  void _missed() {
    if (!sounding) return;
    // Hold the last reading for a moment; strings fade, eyes are slow.
    if (++_quietFrames < 45) return;
    _silence();
    notifyListeners();
  }

  void _silence() {
    sounding = false;
    inTune = false;
    activeString = null;
    level = 0;
    cents = 0;
    _recent.clear();
    _goodFrames = _quietFrames = _strayFrames = 0;
  }

  // ---- choices ----

  void _switchTo(Instrument i) {
    instrument = i;
    _fresh();
    _save('instrument', i.name);
  }

  /// Forgets everything about the strings that were being tuned.
  void _fresh() {
    lockedString = null;
    tuned.clear();
    switchedFrom = null;
    _undoTimer?.cancel();
    _smart.reset();
    _silence();
  }

  void chooseInstrument(Instrument i) {
    if (i == instrument) return;
    stopTone();
    _switchTo(i);
    notifyListeners();
  }

  /// Shows or hides an instrument. The last one always stays.
  void setShown(Instrument i, bool on) {
    if (on ? !_hidden.contains(i) : _hidden.contains(i) || instruments.length == 1) return;
    on ? _hidden.remove(i) : _hidden.add(i);
    _save('hidden', _hidden.map((h) => h.name).join(','));
    _smart.reset();
    if (switchedFrom == i) switchedFrom = null;
    if (!on && i == instrument) {
      stopTone();
      _switchTo(instruments.first);
    }
    notifyListeners();
  }

  /// Takes back a smart switch and stops guessing: it was wrong once already.
  void undoSwitch() {
    final back = switchedFrom;
    if (back == null) return;
    _switchTo(back);
    setSmart(false);
  }

  void setSmart(bool on) {
    smart = on;
    _smart.reset();
    _save('smart', on ? 'on' : 'off');
    notifyListeners();
  }

  void chooseTuning(Tuning t) {
    _selected[instrument] = t;
    stopTone();
    _fresh();
    _save('tuning.${instrument.name}', t.id);
    notifyListeners();
  }

  void toggleLock(int string) {
    final tone = playingTone;
    stopTone();
    lockedString = lockedString == string ? null : string;
    _silence();
    _smart.reset();
    // Moving through the strings by ear keeps the tone going.
    if (tone && lockedString != null) playTone();
    notifyListeners();
  }

  void setA4(int hz) {
    a4 = hz.clamp(minA4, maxA4);
    tuned.clear();
    _silence();
    _smart.reset();
    _save('a4', '$a4');
    notifyListeners();
  }

  void setNaming(NoteNaming n) {
    naming = n;
    _save('naming', n.name);
    notifyListeners();
  }

  void setTheme(ThemeChoice t) {
    theme = t;
    _save('theme', t.name);
    notifyListeners();
  }

  // ---- reference tone ----

  Future<void> playTone() async {
    final string = lockedString;
    if (string == null) return;
    _toneTimer?.cancel();
    playingTone = true;
    _session++;
    if (mic == Mic.listening || mic == Mic.starting) mic = Mic.unknown;
    _silence();
    notifyListeners();
    final session = _session;
    try {
      await _native.stop();
      if (session != _session) return;
      await _native.play(pluckTone(targetHz(string)), toneRate);
    } catch (e) {
      debugPrint('Tone failed: $e');
      if (session == _session) stopTone();
      return;
    }
    if (session != _session) return;
    _toneTimer = Timer(Duration(milliseconds: (toneSeconds * 1000).round() + 100), stopTone);
  }

  void _endTone() {
    _toneTimer?.cancel();
    playingTone = false;
  }

  void stopTone() {
    if (!playingTone) return;
    _session++;
    _endTone();
    notifyListeners();
    _native.stopPlaying().then((_) => resume()).catchError((Object e) => debugPrint('$e'));
  }

  @override
  void dispose() {
    _toneTimer?.cancel();
    _undoTimer?.cancel();
    super.dispose();
  }
}
