import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../core/tuner.dart';
import 'look.dart';
import 'motion.dart';
import 'shapes.dart';

/// The water: a scale with the fish swimming towards the right pitch, the
/// distance in cents above it and its wake below.
class Stage extends StatelessWidget {
  const Stage({super.key, required this.motion, required this.tuner, required this.look});
  final Motion motion;
  final Tuner tuner;
  final Look look;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _StagePainter(motion, tuner.sounding, tuner.inTune, look),
      ),
    ),
  );
}

class _StagePainter extends CustomPainter {
  _StagePainter(this.m, this.sounding, this.inTune, this.look) : super(repaint: m);
  final Motion m;
  final bool sounding, inTune;
  final Look look;

  void _text(Canvas canvas, String text, double size, double weight, Color color, Offset centre) {
    final p = TextPainter(
      text: TextSpan(
        text: text,
        style: type(size, weight: weight, color: color, height: 1),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    p.paint(canvas, centre - Offset(p.width / 2, p.height / 2));
    p.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fish = math.min(size.height * 0.13, 30.0);
    final pill = math.min(size.height * 0.2, 46.0);
    final mid = size.width / 2, half = mid - fish * 1.4;
    final y = pill + 12 + fish * 0.85;
    final top = y - fish, bottom = size.height - 26;
    double at(num cents) => mid + Motion.place(cents.toDouble()) * half;

    canvas
      ..save()
      ..clipRect(Offset.zero & size);

    // The lane is exactly as wide as "in tune".
    canvas.drawRRect(
      RRect.fromLTRBR(at(-Tuner.inTuneCents), top, at(Tuner.inTuneCents), bottom, const Radius.circular(10)),
      Paint()..color = look.tint(0.2),
    );
    final line = Paint();
    for (final c in const [-50, -30, -20, -10, 0, 10, 20, 30, 50]) {
      line
        ..color = look.tint(c == 0 ? 0.6 : 0.2)
        ..strokeWidth = c == 0 ? 2.5 : 1.5;
      canvas.drawLine(Offset(at(c), top), Offset(at(c), bottom), line);
      if (c.abs() != 30) {
        _text(canvas, '${c.abs()}', 14, 600, look.quiet, Offset(at(c), size.height - 11));
      }
    }

    // The wake drifts down: straight means steady, slanted means it moves.
    final speed = (bottom - y) / Motion.trailSeconds;
    final wake = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5;
    for (var i = 1; i < m.trail.length; i++) {
      final a = m.trail[i - 1], b = m.trail[i];
      if (a.string != b.string || b.time - a.time > 0.1) continue;
      final age = (m.clock - b.time) / Motion.trailSeconds;
      canvas.drawLine(
        Offset(mid + a.position * half, y + (m.clock - a.time) * speed),
        Offset(mid + b.position * half, y + (m.clock - b.time) * speed),
        wake..color = Color.lerp(look.ink, look.ground, 0.15 + 0.7 * age)!,
      );
    }

    final fx = mid + m.position * half;
    canvas
      ..save()
      ..translate(fx, y)
      ..scale(m.facing.abs() < 0.12 ? 0.12 * (m.facing < 0 ? -1 : 1) : m.facing, 1)
      // The tail makes it back-heavy; centre the whole animal.
      ..translate(fish * 0.28, 0);
    paintFish(canvas, fish, look.ink, look.ground, wag: m.wag);
    canvas.restore();

    if (sounding) {
      final c = m.shownCents;
      final label = c > 0 ? '+$c' : '$c'.replaceFirst('-', '−');
      final w = pill * (label.length > 3 ? 2.1 : 1.65);
      final x = fx.clamp(w / 2, size.width - w / 2);
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(x, pill / 2), width: w, height: pill),
            Radius.circular(pill / 2),
          ),
          Paint()..color = look.ink,
        )
        ..drawPath(
          Path()
            ..moveTo(fx - 8, pill - 2)
            ..lineTo(fx + 8, pill - 2)
            ..lineTo(fx, pill + 8)
            ..close(),
          Paint()..color = look.ink,
        );
      _text(canvas, label, pill * 0.62, 850, look.ground, Offset(x, pill / 2));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.sounding != sounding || old.inTune != inTune || old.look != look || old.m != m;
}
