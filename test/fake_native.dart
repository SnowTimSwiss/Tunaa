import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunaa/core/music.dart';
import 'package:tunaa/core/tuner.dart';
import 'package:tunaa/main.dart';
import 'package:tunaa/native.dart';
import 'package:tunaa/strings.dart';

import 'synth.dart';

/// A phone that hears exactly what the test plays.
class FakeNative extends Native {
  MicPermission permission = MicPermission.granted;
  MicPermission answer = MicPermission.granted;
  double? rate = 48000;
  final saved = <String, String>{};
  final log = <String>[];
  void Function(Float32List)? _listener;

  bool get listening => _listener != null;
  void hear(Float32List audio) => _listener?.call(audio);

  @override
  Future<MicPermission> micStatus() async => permission;
  @override
  Future<MicPermission> requestMic() async => permission = answer;
  @override
  Future<double?> start(void Function(Float32List) onAudio) async {
    log.add('start');
    if (rate != null) _listener = onAudio;
    return rate;
  }

  @override
  Future<void> stop() async {
    log.add('stop');
    _listener = null;
  }

  @override
  Future<void> play(Int16List samples, int sampleRate) async => log.add('play ${samples.length}');
  @override
  Future<void> stopPlaying() async => log.add('stopPlaying');
  @override
  Future<void> openSettings() async => log.add('settings');
  bool canOpen = true;
  @override
  Future<bool> openLink(String url) async {
    log.add(url);
    return canOpen;
  }

  @override
  Future<Map<String, Object?>> load() async => saved;
  @override
  Future<void> save(String key, String value) async => saved[key] = value;
}

Future<void> loadFonts() async {
  for (final f in ['Anybody', 'TunaaSymbols']) {
    final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
    await (FontLoader(f)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

class Rig {
  Rig(this.tester, this.native, this.tuner, this.strings);
  final WidgetTester tester;
  final FakeNative native;
  final Tuner tuner;
  final Strings strings;

  static Future<Rig> start(
    WidgetTester tester, {
    String language = 'de',
    Map<String, String> saved = const {},
    MicPermission permission = MicPermission.granted,
    double? rate = 48000,
  }) async {
    final native = FakeNative()
      ..saved.addAll(saved)
      ..permission = permission
      ..rate = rate;
    final strings = Strings(language);
    final tuner = Tuner(native, defaultNaming: strings.defaultNaming);
    await tuner.loadSettings();
    await tester.pumpWidget(TunaaApp(tuner: tuner, strings: strings));
    await tester.pump();
    final rig = Rig(tester, native, tuner, strings);
    addTearDown(tuner.dispose);
    await rig.play(silence(.3));
    return rig;
  }

  /// Plays audio in real 20 ms steps while the UI animates.
  Future<void> play(Float32List audio) async {
    const chunk = 960;
    for (var i = 0; i + chunk <= audio.length; i += chunk) {
      native.hear(Float32List.sublistView(audio, i, i + chunk));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> pluckMidi(num midi, {double cents = 0, double seconds = .8, double level = .1}) =>
      play(pluck(440.0 * math.pow(2, (midi - 69 + cents / 100) / 12), seconds: seconds, level: level));

  /// Lets the last note die away and every timer run out.
  Future<void> settle() async {
    await play(silence(1.4));
    await tester.pump(const Duration(seconds: 7));
  }

  String note(int string) => noteName(tuner.tuning.strings[string], tuner.naming, flats: tuner.tuning.flats);
}
