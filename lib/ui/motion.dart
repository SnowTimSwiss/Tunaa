import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../core/tuner.dart';

/// Where the pitch was at one moment. [string] tells notes apart.
typedef Track = ({double time, double position, int string});

/// Turns the tuner's readings into smooth movement. Runs only while something
/// actually moves, so an idle Tunaa costs no frames and no battery.
class Motion extends ChangeNotifier {
  Motion(this._tuner, TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
    _tuner.addListener(_wake);
  }

  final Tuner _tuner;
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  /// Fish position, -1 (far too low) .. 0 .. 1 (far too high).
  double position = 0;
  double _velocity = 0;

  /// 1 faces right, -1 faces left; in between while turning.
  double facing = 1;
  double level = 0;
  double phase = 0;
  double wag = 0;

  /// The wake behind the fish: the last [trailSeconds], oldest first.
  final List<Track> trail = [];
  static const trailSeconds = 5.0;
  double clock = 0;

  /// The cents to print, refreshed slowly enough to be read.
  int shownCents = 0;
  double _shownAt = -1;

  int? _noteString;
  double _noteAt = 0;

  /// Set from MediaQuery.
  bool reduced = false;

  /// Fine near the centre, coarse at the edges.
  static double place(double cents) =>
      cents.sign * math.pow((cents.abs() / 50).clamp(0.0, 1.0), 0.75).toDouble();

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 1 / 60 : math.min(0.05, (now - _last).inMicroseconds / 1e6);
    _last = now;

    clock += dt;

    final target = _tuner.sounding ? place(_tuner.cents) : 0.0;
    // Critically damped spring, integrated in small steps.
    const stiffness = 20.0;
    for (var i = 0; i < 4; i++) {
      final h = dt / 4;
      _velocity += (stiffness * stiffness * (target - position) - 2 * stiffness * _velocity) * h;
      position += _velocity * h;
    }
    // It looks where it has to go: right means tune up.
    final heading = !_tuner.sounding || _tuner.cents <= 0 ? 1.0 : -1.0;
    if (!_tuner.inTune) facing += (heading - facing) * (1 - math.exp(-14 * dt));

    level += (_tuner.level - level) * (1 - math.exp(-12 * dt));
    // The wake shows the measured pitch, not the fish catching up with it. The
    // first moment of a note is all attack and no pitch, so it is left out.
    trail.removeWhere((t) => clock - t.time > trailSeconds);
    if (_tuner.sounding) {
      final string = _tuner.activeString ?? -1;
      if (string != _noteString) {
        _noteString = string;
        _noteAt = clock;
      }
      if (clock - _noteAt > 0.12) trail.add((time: clock, position: target, string: string));
      if (clock - _shownAt > 0.12) {
        shownCents = _tuner.cents.round();
        _shownAt = clock;
      }
    } else {
      _shownAt = -1;
      _noteString = null;
    }
    phase += dt * 2 * math.pi;
    wag = reduced
        ? 0
        : math.sin(phase * (_tuner.inTune ? 1.2 : 2.4)) *
              (_velocity.abs() * 0.5 + level * 0.7).clamp(0.0, 1.0);
    notifyListeners();

    if (!_tuner.sounding &&
        trail.isEmpty &&
        level < 0.004 &&
        position.abs() < 0.001 &&
        _velocity.abs() < 0.001 &&
        (facing - 1).abs() < 0.01) {
      position = _velocity = level = wag = 0;
      facing = 1;
      _ticker.stop();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _tuner.removeListener(_wake);
    _ticker.dispose();
    super.dispose();
  }
}
