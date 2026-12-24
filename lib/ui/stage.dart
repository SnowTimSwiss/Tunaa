import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../core/tuner.dart';
import 'look.dart';
import 'motion.dart';
import 'shapes.dart';

/// The water line: a scale with the fish swimming towards the right pitch.
class Stage extends StatelessWidget {
  const Stage({super.key, required this.motion, required this.tuner, required this.look});
  final Motion motion;
  final Tuner tuner;
  final Look look;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(size: Size.infinite, painter: _StagePainter(motion, tuner.inTune, look)),
    ),
  );
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.m, this.inTune, this.look) : super(repaint: m);
  final Motion m;
  final bool inTune;
  final Look look;

  @override
  void paint(Canvas canvas, Size size) {
    final fish = math.min(size.height * 0.27, 40.0);
    final y = size.height * 0.46, mid = size.width / 2, half = mid - fish * 1.7;

    // Ticks, close together where it matters.
    final tick = Paint()..strokeCap = StrokeCap.round;
    for (final c in const [-50, -40, -30, -20, -10, 0, 10, 20, 30, 40, 50]) {
      final x = mid + Motion.place(c.toDouble()) * half;
      final long = c == 0 || c.abs() == 50;
      tick
        ..color = look.tint(long ? 0.55 : 0.32)
        ..strokeWidth = 2.5;
      final top = y + fish * 1.35;
      canvas.drawLine(Offset(x, top), Offset(x, top + (long ? 12 : 7)), tick);
    }

    // The harbour: once the whole fish fits inside, the string is in tune.
    final gate = fish * 2.2;
    final gatePaint = Paint()
      ..color = look.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final side in const [-1.0, 1.0]) {
      final x = mid + side * gate;
      canvas.drawPath(
        Path()
          ..moveTo(x - side * fish * 0.45, y - fish * 1.15)
          ..quadraticBezierTo(x + side * fish * 0.12, y, x - side * fish * 0.45, y + fish * 1.15),
        gatePaint,
      );
    }

    // The string, swinging with the real loudness.
    final amp = m.reduced ? 0.0 : m.level * fish * 0.42;
    final fx = mid + m.position * half;
    final path = Path();
    for (var x = 0.0; x <= size.width; x += 4) {
      final ends = math.sin(math.pi * x / size.width);
      final wave = math.sin(x / size.width * math.pi * 7) * math.cos(m.phase * 5);
      final p = y + wave * ends * amp;
      x == 0 ? path.moveTo(x, p) : path.lineTo(x, p);
    }
    canvas
      ..save()
      // Leave some air around the fish so it reads at a glance.
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addOval(Rect.fromCenter(center: Offset(fx, y), width: fish * 3.7, height: fish * 3)),
      )
      ..drawPath(
        path,
        Paint()
          ..color = look.tint(0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      )
      ..restore()
      ..save()
      ..translate(fx, y)
      ..rotate(m.reduced ? 0 : (m.position * 0.1))
      ..scale(m.facing.abs() < 0.12 ? 0.12 * (m.facing < 0 ? -1 : 1) : m.facing, 1)
      // The tail makes it back-heavy; centre the whole animal.
      ..translate(fish * 0.28, 0);
    paintFish(canvas, fish, look.ink, look.ground, wag: m.wag);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StagePainter old) => old.inTune != inTune || old.look != look || old.m != m;
}

/// The strings with their note buttons. The played one vibrates.
class StringsPainter extends CustomPainter {
  StringsPainter({
    required this.motion,
    required this.look,
    required this.midi,
    required this.active,
    required this.locked,
    required this.bottom,
  }) : super(repaint: motion);
  final Motion motion;
  final Look look;
  final List<int> midi;
  final int? active, locked;

  /// Where the strings end, measured from the bottom edge.
  final double bottom;

  @override
  void paint(Canvas canvas, Size size) {
    final n = midi.length, slot = size.width / n, end = size.height - bottom;
    for (var i = 0; i < n; i++) {
      final x = slot * (i + 0.5);
      final thick = (1.6 + (64 - midi[i]) * 0.115).clamp(1.6, 6.5);
      final isActive = i == active;
      final dim = locked != null && locked != i;
      final paint = Paint()
        ..color = look.tint(isActive ? 1 : (dim ? 0.18 : 0.42))
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = thick;
      final amp = isActive && !motion.reduced ? motion.level * math.min(slot * 0.16, 9) : 0.0;
      if (amp < 0.2) {
        canvas.drawLine(Offset(x, 0), Offset(x, end), paint);
        continue;
      }
      // A plucked string blurs into a spindle: both extremes at once.
      final swing = amp * math.cos(motion.phase * 9);
      canvas
        ..drawPath(_bow(x, end, amp), paint..color = look.tint(0.3))
        ..drawPath(_bow(x, end, -amp), paint)
        ..drawPath(_bow(x, end, swing), paint..color = look.ink);
    }
  }

  static Path _bow(double x, double end, double a) => Path()
    ..moveTo(x, 0)
    ..cubicTo(x + a * 1.33, end * 0.33, x + a * 1.33, end * 0.67, x, end);

  @override
  bool shouldRepaint(StringsPainter old) =>
      old.look != look || old.midi != midi || old.active != active || old.locked != locked;
}
