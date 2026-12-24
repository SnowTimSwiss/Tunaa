import 'dart:math' as math;
import 'dart:typed_data';

class PitchFrame {
  const PitchFrame(this.hz, this.clarity, this.rms);

  /// Null when no clear tone is playing.
  final double? hz;
  final double clarity;
  final double rms;
}

/// Streaming monophonic pitch detector.
///
/// 1. A low-passed, decimated copy of the signal is searched over the whole
///    range with a normalised autocorrelation (McLeod style). That is cheap
///    and copes with phone microphones that swallow a bass's fundamental.
/// 2. The winner is refined on the full-rate signal, and again over several
///    periods at once, for sub-cent resolution.
class PitchDetector {
  PitchDetector(this.sampleRate) : _factor = math.max(1, (sampleRate / 11500).round()) {
    _dRate = sampleRate / _factor;
    _maxLag = (_dRate / _minHz).ceil();
    _minLag = math.max(2, (_dRate / _maxHz).floor());
    _window = (_dRate * 0.085).round();
    hop = (sampleRate * 0.021).round();
    _full = Float64List(_fullSize * 2);
    _dec = Float64List(_decSize * 2);
    _nsdf = Float64List(_maxLag + 2);
    _fir = _lowPass(_factor);
    _firHist = Float64List(_fir.length * 2);
    _dcR = 1 - 2 * math.pi * 15 / sampleRate;
  }

  static const _minHz = 28.0, _maxHz = 1100.0;
  static const _fullSize = 16384, _decSize = 4096;

  final double sampleRate;
  final int _factor;
  late final int hop;
  late final double _dRate, _dcR;
  late final int _maxLag, _minLag, _window;

  // Both rings are written twice, half a buffer apart, so that the most recent
  // samples are always available as one contiguous run.
  late final Float64List _full, _dec, _nsdf, _fir, _firHist;
  int _fullPos = 0, _decPos = 0, _firPos = 0, _phase = 0, _sinceHop = 0;
  int _filled = 0;
  double _dcX = 0, _dcY = 0, _energy = 0;

  double _background = 0;
  int _bgFrames = 0;
  bool _active = false;

  static Float64List _lowPass(int factor) {
    if (factor == 1) return Float64List.fromList([1]);
    final n = 12 * factor + 1, mid = (n - 1) / 2, fc = 0.40 / factor;
    final h = Float64List(n);
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      final x = i - mid;
      final sinc = x == 0 ? 2 * fc : math.sin(2 * math.pi * fc * x) / (math.pi * x);
      h[i] = sinc * (0.54 - 0.46 * math.cos(2 * math.pi * i / (n - 1)));
      sum += h[i];
    }
    for (var i = 0; i < n; i++) {
      h[i] /= sum;
    }
    return h;
  }

  void reset() {
    _filled = 0;
    _sinceHop = 0;
    _energy = 0;
    _background = 0;
    _bgFrames = 0;
    _active = false;
  }

  /// Feeds samples in -1..1 and calls [onFrame] about every 21 ms of audio.
  void add(Float32List samples, void Function(PitchFrame) onFrame) {
    final taps = _fir.length;
    for (var s = 0; s < samples.length; s++) {
      final x = samples[s].toDouble();
      final y = x - _dcX + _dcR * _dcY;
      _dcX = x;
      _dcY = y;
      _full[_fullPos] = y;
      _full[_fullPos + _fullSize] = y;
      _fullPos = (_fullPos + 1) & (_fullSize - 1);
      _energy += y * y;

      _firHist[_firPos] = y;
      _firHist[_firPos + taps] = y;
      _firPos = _firPos + 1 == taps ? 0 : _firPos + 1;
      if (++_phase == _factor) {
        _phase = 0;
        var acc = 0.0;
        for (var i = 0; i < taps; i++) {
          acc += _fir[i] * _firHist[_firPos + i];
        }
        _dec[_decPos] = acc;
        _dec[_decPos + _decSize] = acc;
        _decPos = (_decPos + 1) & (_decSize - 1);
        _filled++;
      }
      if (++_sinceHop == hop) {
        final rms = math.sqrt(_energy / hop);
        _sinceHop = 0;
        _energy = 0;
        if (_filled >= _window + _maxLag + 2) onFrame(_analyse(rms));
      }
    }
  }

  PitchFrame _analyse(double rms) {
    PitchFrame quiet(double clarity) {
      // While nothing plays, learn how loud the room is (hum, fans, talking).
      // Slow to rise, or the noisy attack of a note would mute the note itself.
      _background += (rms - _background) * (rms < _background ? 0.2 : 0.003);
      _active = false;
      return PitchFrame(null, clarity, rms);
    }

    if (_bgFrames < 3) {
      // Anything louder than a room is a string that is already ringing.
      _background += (math.min(rms, 0.01) - _background) / ++_bgFrames;
      return PitchFrame(null, 0, rms);
    }
    if (rms < 1.0e-4) return quiet(0);
    // A new note must stand out from the room; a ringing one may fade into it.
    if (rms < _background * (_active ? 1.15 : 1.5)) return quiet(0);

    final coarse = _coarse();
    if (coarse == null || coarse.$2 < (_active ? 0.80 : 0.90)) {
      return quiet(coarse?.$2 ?? 0);
    }
    _active = true;
    if (rms < _background) _background = rms;
    return PitchFrame(sampleRate / _refine(coarse.$1 * _factor), coarse.$2, rms);
  }

  (double, double)? _coarse() {
    final x = _dec, end = _decPos + _decSize, a = end - _window;
    var e0 = 0.0;
    for (var i = a; i < end; i++) {
      e0 += x[i] * x[i];
    }
    if (e0 <= 0) return null;
    var e1 = e0;
    for (var lag = 1; lag <= _maxLag + 1; lag++) {
      final b = a - lag;
      e1 += x[b] * x[b] - x[end - lag] * x[end - lag];
      var acc = 0.0;
      for (var i = 0; i < _window; i++) {
        acc += x[a + i] * x[b + i];
      }
      _nsdf[lag] = 2 * acc / (e0 + e1);
    }

    // Skip the lobe around lag zero, then take the best peak of each positive
    // lobe. The first one close to the overall best is the period.
    var lag = 1;
    while (lag <= _maxLag && _nsdf[lag] > 0) {
      lag++;
    }
    final peaks = <int>[];
    var top = 0.0;
    var current = -1;
    for (; lag <= _maxLag; lag++) {
      final v = _nsdf[lag];
      if (v <= 0) {
        if (current > 0) peaks.add(current);
        current = -1;
      } else if (lag >= _minLag && v >= _nsdf[lag - 1] && v > _nsdf[lag + 1]) {
        if (current < 0 || v > _nsdf[current]) current = lag;
        if (v > top) top = v;
      }
    }
    if (current > 0) peaks.add(current);
    if (peaks.isEmpty) return null;
    for (final p in peaks) {
      final (offset, value) = _parabola(_nsdf[p - 1], _nsdf[p], _nsdf[p + 1]);
      if (value >= top * 0.92) return (p + offset, math.min(1, value));
    }
    return null;
  }

  double _refine(double period) {
    var p = _peakNear(period, _factor + 1, 1) ?? period;
    for (var k = 2; k * p <= 2400 && k <= 16; k *= 2) {
      final next = _peakNear(k * p, 3, 0.75);
      if (next == null) break;
      p = next / k;
    }
    return p;
  }

  /// Best full-rate correlation peak within [radius] samples of [lag].
  /// A [floor] below 1 rejects weak peaks; edge hits are always rejected.
  double? _peakNear(double lag, int radius, double floor) {
    final centre = lag.round(), window = math.max(2048, (lag * 2).round());
    final w = math.min(window, 4800);
    final x = _full, end = _fullPos + _fullSize, a = end - w;
    if (centre - radius - 1 < 1 || centre + radius + 1 + w >= _fullSize) return null;
    var e0 = 0.0;
    for (var i = a; i < end; i++) {
      e0 += x[i] * x[i];
    }
    final n = 2 * radius + 3;
    final v = Float64List(n);
    for (var j = 0; j < n; j++) {
      final b = a - (centre - radius - 1 + j);
      var acc = 0.0, e1 = 0.0;
      for (var i = 0; i < w; i++) {
        final y = x[b + i];
        acc += x[a + i] * y;
        e1 += y * y;
      }
      v[j] = 2 * acc / (e0 + e1);
    }
    var best = 1;
    for (var j = 1; j < n - 1; j++) {
      if (v[j] > v[best]) best = j;
    }
    if (v[best] < v[best - 1] || v[best] < v[best + 1]) return null;
    if (floor < 1 && v[best] < floor) return null;
    return centre - radius - 1 + best + _parabola(v[best - 1], v[best], v[best + 1]).$1;
  }

  static (double, double) _parabola(double l, double c, double r) {
    final d = l - 2 * c + r;
    if (d >= 0) return (0, c);
    final o = (0.5 * (l - r) / d).clamp(-0.5, 0.5);
    return (o, c - 0.25 * (l - r) * o);
  }
}
