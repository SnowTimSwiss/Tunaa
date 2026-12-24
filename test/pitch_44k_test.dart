import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunaa/core/music.dart';

import 'synth.dart';

void main() {
  final all = {
    for (final l in tunings.values)
      for (final t in l) ...t.strings,
  };

  const rate = 44100.0;
  test('every open string within a cent at $rate Hz', () {
    for (final m in all) {
      for (final off in [-37.0, 0.0, 14.0]) {
        final hz = midiToHz(m, 440) * math.pow(2, off / 1200);
        expectPitch(
          hz,
          concat([silence(.2, rate: rate), pluck(hz, rate: rate, inharmonicity: 0)]),
          rate: rate,
        );
      }
    }
  });
}
