import 'dart:math' as math;
import 'dart:typed_data';

const toneRate = 44100;
const toneSeconds = 2.6;

/// A soft plucked string at exactly [hz]. Upper partials carry the note on
/// phone speakers, which cannot play a bass's fundamental.
Int16List pluckTone(double hz) {
  final n = (toneRate * toneSeconds).round();
  final out = Float64List(n);
  for (var k = 1; k <= 14 && k * hz < 9000; k++) {
    final amp = math.sin(math.pi * k * 0.21).abs() / math.pow(k, 0.9);
    final decay = 0.9 + 0.35 * k + hz * k / 1200;
    final w = 2 * math.pi * hz * k / toneRate, r = math.exp(-decay / toneRate);
    final c1 = 2 * r * math.cos(w), c2 = r * r;
    var y2 = 0.0, y1 = amp * math.sin(w);
    for (var i = 0; i < n; i++) {
      out[i] += y2;
      final y = c1 * y1 - c2 * y2;
      y2 = y1;
      y1 = y;
    }
  }
  var peak = 1e-9;
  for (final v in out) {
    peak = math.max(peak, v.abs());
  }
  final pcm = Int16List(n), attack = toneRate ~/ 250, release = toneRate ~/ 5;
  for (var i = 0; i < n; i++) {
    final fade = math.min(1.0, math.min(i / attack, (n - 1 - i) / release));
    pcm[i] = (out[i] / peak * fade * 26000).round();
  }
  return pcm;
}
