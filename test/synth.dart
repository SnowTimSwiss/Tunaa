import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tunaa/core/music.dart';
import 'package:tunaa/core/pitch.dart';

/// A plucked string: decaying, slightly inharmonic partials plus noise.
/// [micCutoff] imitates a phone microphone that cannot hear low frequencies.
Float32List pluck(
  double hz, {
  double seconds = 1.0,
  double rate = 48000,
  double level = 0.1,
  double noise = 0.0005,
  double inharmonicity = 0.00005,
  double micCutoff = 0,
  double position = 0.18,
  int seed = 1,
}) {
  final rnd = math.Random(seed), n = (seconds * rate).round();
  final out = Float64List(n);
  for (var k = 1; k <= 24; k++) {
    final f = k * hz * math.sqrt(1 + inharmonicity * k * k);
    if (f > rate * 0.45) break;
    var amp = math.sin(math.pi * k * position).abs() / k;
    if (micCutoff > 0) {
      final r = f / micCutoff;
      amp *= r * r / math.sqrt(1 + r * r * r * r); // 2nd order roll-off
    }
    final decay = 1.2 + 0.5 * k, phase = rnd.nextDouble() * 2 * math.pi;
    // Damped oscillator: y[i] = 2 r cos(w) y[i-1] - r^2 y[i-2].
    final w = 2 * math.pi * f / rate, r = math.exp(-decay / rate);
    var y2 = amp * math.sin(phase - 2 * w) / (r * r), y1 = amp * math.sin(phase - w) / r;
    final c1 = 2 * r * math.cos(w), c2 = r * r;
    for (var i = 0; i < n; i++) {
      final y = c1 * y1 - c2 * y2;
      out[i] += y;
      y2 = y1;
      y1 = y;
    }
  }
  var peak = 1e-9;
  for (final v in out) {
    peak = math.max(peak, v.abs());
  }
  return Float32List.fromList([for (final v in out) v / peak * level + (rnd.nextDouble() * 2 - 1) * noise]);
}

Float32List silence(double seconds, {double rate = 48000, double noise = 0.0005, int seed = 9}) {
  final r = math.Random(seed);
  return Float32List.fromList(
    List.generate((seconds * rate).round(), (_) => (r.nextDouble() * 2 - 1) * noise),
  );
}

Float32List concat(List<Float32List> parts) => Float32List.fromList([for (final p in parts) ...p]);

List<PitchFrame> run(Float32List audio, [double rate = 48000]) {
  final d = PitchDetector(rate), out = <PitchFrame>[];
  // Feed in awkward chunk sizes, as real devices do.
  for (var i = 0; i < audio.length; i += 777) {
    d.add(Float32List.sublistView(audio, i, math.min(i + 777, audio.length)), out.add);
  }
  return out;
}

double median(Iterable<double> v) => (v.toList()..sort())[v.length ~/ 2];

void expectPitch(double hz, Float32List audio, {double rate = 48000, double tolerance = 1.0, String? why}) {
  final heard = run(audio, rate).where((f) => f.hz != null).toList();
  expect(heard.length, greaterThan(15), reason: '$hz Hz barely heard $why');
  final errors = heard.map((f) => centsBetween(f.hz!, hz)).toList();
  expect(median(errors).abs(), lessThan(tolerance), reason: '$hz Hz $why');
  final wild = errors.where((e) => e.abs() > 25).length;
  expect(wild / errors.length, lessThan(0.05), reason: '$hz Hz wild frames $why');
}
