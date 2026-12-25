import 'dart:math' as math;

import 'music.dart';

/// Works out which instrument is being played from the notes it hears.
///
/// Every distinct note votes for each instrument by how well it fits one of
/// its open strings. A note that is two semitones off still counts a little,
/// so a guitarist going down to drop D is not mistaken for a bassist.
class SmartSwitcher {
  static const _threshold = 1.7;
  static const _framesPerNote = 7; // ~150 ms of steady tone
  static const _memory = 4;

  final _votes = <(int, Map<Instrument, double>)>[];
  double? _steadyHz;
  int _steady = 0;

  void reset() {
    _votes.clear();
    _steadyHz = null;
    _steady = 0;
  }

  static double _fit(double hz, Tuning t, double a4) {
    var cents = double.infinity;
    for (final s in t.strings) {
      cents = math.min(cents, centsBetween(hz, midiToHz(s, a4)).abs());
    }
    double bell(double width) => math.exp(-0.5 * math.pow(cents / width, 2));
    return math.log(0.03 + 0.68 * bell(90) + 0.25 * bell(250));
  }

  /// Feeds one frame. Returns another instrument once the evidence is clear.
  /// Only the instruments in [selected] are considered.
  Instrument? add(double? hz, Instrument current, Map<Instrument, Tuning> selected, double a4) {
    if (hz == null) {
      _steadyHz = null;
      _steady = 0;
      return null;
    }
    final last = _steadyHz;
    if (last == null || centsBetween(hz, last).abs() > 40) {
      _steadyHz = hz;
      _steady = 1;
      return null;
    }
    if (++_steady != _framesPerNote) return null;

    final key = (69 + centsBetween(hz, a4) / 100).round();
    _votes.removeWhere((v) => v.$1 == key);
    _votes.add((key, {for (final e in selected.entries) e.key: _fit(hz, e.value, a4)}));
    if (_votes.length > _memory) _votes.removeAt(0);

    // How much the notes speak for [i] over the current instrument. Never drops
    // below zero: a tuned guitar is no argument against picking up the bass.
    double evidence(Instrument i) {
      var sum = 0.0;
      for (final v in _votes) {
        sum = math.max(0, sum * 0.7 + v.$2[i]! - v.$2[current]!);
      }
      return sum;
    }

    final best = selected.keys.reduce((a, b) => evidence(b) > evidence(a) ? b : a);
    if (evidence(best) < _threshold) return null;
    reset();
    return best;
  }
}
