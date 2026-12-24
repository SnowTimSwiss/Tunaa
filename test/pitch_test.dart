import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunaa/core/music.dart';

import 'synth.dart';

void main() {
  final all = {
    for (final l in tunings.values)
      for (final t in l) ...t.strings,
  };

  test('real strings: inharmonic, noisy, different picking positions', () {
    for (final m in all) {
      for (final pos in [0.08, 0.18, 0.31, 0.45]) {
        final hz = midiToHz(m, 440);
        expectPitch(
          hz,
          concat([silence(.2, noise: .003), pluck(hz, noise: .003, position: pos)]),
          tolerance: 3.5,
          why: 'position $pos',
        );
      }
    }
  });

  test('bass through a phone microphone with no low end', () {
    for (final m in [23, 26, 28, 33, 38, 43]) {
      for (final cutoff in [100.0, 180.0]) {
        final hz = midiToHz(m, 440);
        expectPitch(
          hz,
          concat([silence(.2), pluck(hz, micCutoff: cutoff)]),
          tolerance: 3.5,
          why: 'cutoff $cutoff',
        );
      }
    }
  });

  test('silence, noise and mains hum are not notes', () {
    expect(run(silence(1, noise: 0)).where((f) => f.hz != null), isEmpty);
    expect(run(silence(2, noise: .05)).where((f) => f.hz != null), isEmpty);
    final hum = Float32List.fromList(
      List.generate(96000, (i) => .01 * math.sin(2 * math.pi * 50 * i / 48000)),
    );
    expect(run(hum).where((f) => f.hz != null).length, lessThan(10));
  });

  test('quiet playing is heard, and quickly', () {
    final frames = run(concat([silence(.3, noise: .00005), pluck(82.41, level: .003, noise: .00005)]));
    final first = frames.indexWhere((f) => f.hz != null && centsBetween(f.hz!, 82.41).abs() < 10);
    // Frames start once the buffer is full (~0.12 s) and come every 21 ms.
    final latency = 0.12 + first * 0.021 - 0.3;
    expect(first, greaterThan(0));
    expect(latency, lessThan(0.15));
  });

  test('a string already ringing at launch is heard', () {
    expect(run(pluck(110)).where((f) => f.hz != null).length, greaterThan(15));
  });

  test('is far faster than real time', () {
    final audio = concat([silence(.2), pluck(82.41, seconds: 5)]);
    expect(run(audio).where((f) => f.hz != null).length, greaterThan(80));
    final w = Stopwatch()..start();
    run(audio);
    // ignore: avoid_print
    print('5 s of audio analysed in ${w.elapsedMilliseconds} ms');
    expect(w.elapsedMilliseconds, lessThan(1500));
  });
}
