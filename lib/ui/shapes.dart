import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../core/music.dart';

/// The mascot: a plectrum that grew a tail. Faces right, is about 2 wide and
/// centred on its body.
final Path fishBody = () {
  // A guitar pick lying on its side, tip at the right.
  return Path()
    ..moveTo(1.02, 0.10)
    ..cubicTo(0.72, 0.46, 0.12, 0.84, -0.42, 0.80)
    ..cubicTo(-0.78, 0.76, -0.86, 0.36, -0.86, 0.0)
    ..cubicTo(-0.86, -0.36, -0.78, -0.76, -0.42, -0.80)
    ..cubicTo(0.12, -0.84, 0.72, -0.46, 1.02, -0.10)
    ..cubicTo(1.08, -0.03, 1.08, 0.03, 1.02, 0.10)
    ..close();
}();

final Path fishTail = Path()
  ..moveTo(-0.70, 0.0)
  ..cubicTo(-1.00, -0.10, -1.22, -0.40, -1.42, -0.72)
  ..cubicTo(-1.50, -0.82, -1.66, -0.76, -1.63, -0.62)
  ..cubicTo(-1.54, -0.22, -1.54, 0.22, -1.63, 0.62)
  ..cubicTo(-1.66, 0.76, -1.50, 0.82, -1.42, 0.72)
  ..cubicTo(-1.22, 0.40, -1.00, 0.10, -0.70, 0.0)
  ..close();

/// Paints the fish at the origin. [wag] in -1..1 swings the tail.
void paintFish(Canvas canvas, double size, Color ink, Color ground, {double wag = 0}) {
  final paint = Paint()..color = ink;
  canvas
    ..save()
    ..scale(size)
    ..save()
    ..translate(-0.70, 0)
    ..scale(1 - 0.10 * wag.abs(), 1)
    ..rotate(0.28 * wag)
    ..translate(0.70, 0)
    ..drawPath(fishTail, paint)
    ..restore()
    ..drawPath(fishBody, paint)
    ..drawCircle(const Offset(0.46, -0.16), 0.115, Paint()..color = ground)
    ..drawPath(
      Path()
        ..moveTo(0.02, -0.34)
        ..quadraticBezierTo(-0.18, 0, 0.02, 0.34),
      Paint()
        ..color = ground
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 0.09,
    )
    ..restore();
}

/// Small line and silhouette icons, drawn in a 24 unit box.
enum Glyph { guitar, bass, ukulele, smart, sliders, chevron, speaker, stop, check, close, minus, plus }

class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.glyph, {super.key, required this.color, this.size = 24});
  final Glyph glyph;
  final Color color;
  final double size;

  static Glyph ofInstrument(Instrument i) => switch (i) {
    Instrument.guitar => Glyph.guitar,
    Instrument.bass => Glyph.bass,
    Instrument.ukulele => Glyph.ukulele,
  };

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GlyphPainter(glyph, color));
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);
  final Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final fill = Paint()..color = color;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (glyph) {
      case Glyph.guitar:
        _instrument(canvas, fill, _acoustic(1), hole: 2.0, neck: 11, neckWidth: 2.2);
      case Glyph.ukulele:
        _instrument(canvas, fill, _acoustic(0.8), hole: 1.7, neck: 8.2, neckWidth: 2.2);
      case Glyph.bass:
        _instrument(canvas, fill, _electric(), hole: 0, neck: 12.5, neckWidth: 1.9);
      case Glyph.smart:
        // Two arrows chasing each other around a note head.
        for (final turn in [0.0, math.pi]) {
          canvas
            ..save()
            ..translate(12, 12)
            ..rotate(turn)
            ..drawArc(Rect.fromCircle(center: Offset.zero, radius: 8.6), -2.75, 2.15, false, line)
            ..drawPath(
              Path()
                ..moveTo(8.9, -8.2)
                ..lineTo(7.4, -4.0)
                ..lineTo(3.1, -5.2),
              line,
            )
            ..restore();
        }
        canvas.drawCircle(const Offset(12, 12), 2.7, fill);
      case Glyph.sliders:
        for (final (y, x) in [(6.0, 15.5), (12.0, 8.0), (18.0, 13.5)]) {
          canvas
            ..drawLine(Offset(3.5, y), Offset(x - 3.4, y), line)
            ..drawLine(Offset(x + 3.4, y), Offset(20.5, y), line)
            ..drawCircle(Offset(x, y), 2.1, line);
        }
      case Glyph.chevron:
        canvas.drawPath(
          Path()
            ..moveTo(6, 9.5)
            ..lineTo(12, 15.5)
            ..lineTo(18, 9.5),
          line,
        );
      case Glyph.speaker:
        canvas
          ..drawPath(
            Path()
              ..moveTo(3.5, 9.5)
              ..lineTo(7, 9.5)
              ..lineTo(12, 5.2)
              ..lineTo(12, 18.8)
              ..lineTo(7, 14.5)
              ..lineTo(3.5, 14.5)
              ..close(),
            fill,
          )
          ..drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 4.4), -0.85, 1.7, false, line)
          ..drawArc(Rect.fromCircle(center: const Offset(12, 12), radius: 8.6), -0.85, 1.7, false, line);
      case Glyph.stop:
        canvas.drawRRect(RRect.fromLTRBR(6, 6, 18, 18, const Radius.circular(2.5)), fill);
      case Glyph.check:
        canvas.drawPath(
          Path()
            ..moveTo(4.5, 12.8)
            ..lineTo(9.8, 18)
            ..lineTo(19.5, 6.8),
          line,
        );
      case Glyph.close:
        canvas
          ..drawLine(const Offset(6, 6), const Offset(18, 18), line)
          ..drawLine(const Offset(18, 6), const Offset(6, 18), line);
      case Glyph.minus:
        canvas.drawLine(const Offset(5, 12), const Offset(19, 12), line);
      case Glyph.plus:
        canvas
          ..drawLine(const Offset(5, 12), const Offset(19, 12), line)
          ..drawLine(const Offset(12, 5), const Offset(12, 19), line);
    }
  }

  static Path _acoustic(double s) => Path()
    ..moveTo(0, -6.2 * s)
    ..cubicTo(4.6 * s, -6.4 * s, 4.9 * s, -2.8 * s, 3.8 * s, -0.8 * s)
    ..cubicTo(3.3 * s, 0.4 * s, 6.2 * s, 1.6 * s, 5.9 * s, 4.9 * s)
    ..cubicTo(5.6 * s, 8.4 * s, 2.6 * s, 8.8 * s, 0, 8.8 * s)
    ..cubicTo(-2.6 * s, 8.8 * s, -5.6 * s, 8.4 * s, -5.9 * s, 4.9 * s)
    ..cubicTo(-6.2 * s, 1.6 * s, -3.3 * s, 0.4 * s, -3.8 * s, -0.8 * s)
    ..cubicTo(-4.9 * s, -2.8 * s, -4.6 * s, -6.4 * s, 0, -6.2 * s)
    ..close();

  static Path _electric() => Path()
    ..moveTo(1.2, -3.6)
    ..cubicTo(2.6, -3.4, 3.2, -6.0, 5.0, -5.6)
    ..cubicTo(6.6, -5.0, 4.6, -1.6, 4.4, 0.4)
    ..cubicTo(4.2, 2.2, 6.4, 3.2, 5.6, 6.0)
    ..cubicTo(4.8, 8.8, 1.6, 8.8, -0.6, 8.6)
    ..cubicTo(-4.0, 8.4, -6.0, 6.8, -5.6, 4.2)
    ..cubicTo(-5.2, 2.2, -4.0, 1.4, -4.4, -0.8)
    ..cubicTo(-4.8, -3.2, -7.2, -6.8, -5.2, -8.0)
    ..cubicTo(-3.2, -8.8, -2.8, -4.0, -1.2, -3.6)
    ..close();

  void _instrument(
    Canvas canvas,
    Paint fill,
    Path body, {
    required double hole,
    required double neck,
    required double neckWidth,
  }) {
    canvas
      ..save()
      ..translate(8.6, 15.4)
      ..rotate(math.pi / 4)
      ..scale(0.92);
    var shape = body;
    if (hole > 0) {
      shape = Path.combine(
        PathOperation.difference,
        body,
        Path()..addOval(Rect.fromCircle(center: const Offset(0, -0.4), radius: hole)),
      );
    }
    final top = -neck - 4.4;
    canvas
      ..drawPath(shape, fill)
      ..drawRect(Rect.fromLTRB(-neckWidth / 2, top, neckWidth / 2, hole > 0 ? -2.6 : -3), fill)
      ..drawRRect(
        RRect.fromLTRBR(
          -neckWidth * 0.95,
          top - 3.2,
          neckWidth * 0.95,
          top + 0.6,
          const Radius.circular(0.9),
        ),
        fill,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.color != color;
}
