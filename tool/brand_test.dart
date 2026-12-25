// Draws every icon and store graphic from the same shapes as the app:
//   flutter test tool/brand_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunaa/ui/look.dart';
import 'package:tunaa/ui/shapes.dart';

import '../test/fake_native.dart';

const ground = Color(0xFFFFB52E), ink = Color(0xFF2B1400);

Future<void> save(String path, int w, int h, void Function(Canvas) draw, {bool opaque = false}) async {
  final r = ui.PictureRecorder();
  draw(Canvas(r));
  final image = await r.endRecording().toImage(w, h);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
  if (opaque) {
    // App Store and Google Play want icons without an alpha channel.
    final r = await Process.run('convert', [path, '-alpha', 'off', path]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
  }
}

/// The fish on its string, centred in a square of [s].
void mark(Canvas c, double s, {double scale = 1, Color ink = ink, Color hole = ground, bool string = true}) {
  final f = s * 0.25 * scale;
  c
    ..save()
    ..translate(s / 2, s / 2);
  if (string) {
    final line = Paint()
      ..color = ink
      ..strokeWidth = f * 0.17;
    c
      ..drawLine(Offset(-s / 2, 0), Offset(-f * 1.62, 0), line)
      ..drawLine(Offset(f * 1.60, 0), Offset(s / 2, 0), line);
  }
  c.translate(f * 0.28, 0);
  paintFish(c, f, ink, hole);
  c.restore();
}

void main() {
  testWidgets('brand', (tester) async {
    await loadFonts();
    await tester.runAsync(() async {
      void full(Canvas c, double s) {
        c.drawColor(ground, BlendMode.src);
        mark(c, s, scale: 0.98);
      }

      // Android
      const res = 'android/app/src/main/res';
      for (final (d, k) in [
        ('mdpi', 1.0),
        ('hdpi', 1.5),
        ('xhdpi', 2.0),
        ('xxhdpi', 3.0),
        ('xxxhdpi', 4.0),
      ]) {
        final s = (108 * k).round(), l = (48 * k).round();
        await save('$res/mipmap-$d/ic_launcher_foreground.png', s, s, (c) => mark(c, 108 * k, scale: 0.72));
        // Android recolours this one for themed icons; the eye must be a real hole.
        await save('$res/mipmap-$d/ic_launcher_monochrome.png', s, s, (c) {
          c.saveLayer(null, Paint());
          mark(c, 108 * k, scale: 0.72, ink: const Color(0xFF000000), hole: const Color(0xFF000000));
          final f = 108 * k * 0.25 * 0.72;
          c
            ..translate(54 * k + f * 0.28, 54 * k)
            ..scale(f)
            ..drawCircle(const Offset(0.46, -0.16), 0.115, Paint()..blendMode = BlendMode.clear)
            ..drawPath(
              Path()
                ..moveTo(0.02, -0.34)
                ..quadraticBezierTo(-0.18, 0, 0.02, 0.34),
              Paint()
                ..blendMode = BlendMode.clear
                ..style = PaintingStyle.stroke
                ..strokeCap = StrokeCap.round
                ..strokeWidth = 0.09,
            );
        });
        await save('$res/mipmap-$d/ic_launcher.png', l, l, (c) {
          c.clipRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, 48 * k, 48 * k), Radius.circular(11 * k)));
          full(c, 48 * k);
        });
      }

      // iOS
      const set = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
      final contents = jsonDecode(File('$set/Contents.json').readAsStringSync()) as Map<String, dynamic>;
      for (final i in (contents['images'] as List).cast<Map<String, dynamic>>()) {
        final side = double.parse((i['size'] as String).split('x').first);
        final px = (side * double.parse((i['scale'] as String).replaceAll('x', ''))).round();
        await save('$set/${i['filename']}', px, px, (c) => full(c, px.toDouble()), opaque: true);
      }
      for (final (suffix, k) in [('', 1.0), ('@2x', 2.0), ('@3x', 3.0)]) {
        await save(
          'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage$suffix.png',
          (200 * k).round(),
          (200 * k).round(),
          (c) => mark(c, 200 * k, string: false),
        );
      }

      // Stores
      await save('store/graphics/icon-512.png', 512, 512, (c) => full(c, 512), opaque: true);
      for (final (lang, line) in [
        ('de', 'Gitarre, Bass und Ukulele.\nOhne Werbung.'),
        ('en', 'Guitar, bass and ukulele.\nNo ads.'),
        ('fr', 'Guitare, basse et ukulélé.\nSans pub.'),
        ('it', 'Chitarra, basso e ukulele.\nSenza pubblicità.'),
        ('es', 'Guitarra, bajo y ukelele.\nSin anuncios.'),
      ]) {
        await save('store/graphics/feature-$lang.png', 1024, 500, (c) {
          c.drawColor(ground, BlendMode.src);
          for (final (i, w) in [9.0, 7.0, 5.0, 3.5].indexed) {
            c.drawRect(Rect.fromLTWH(0, 392.0 + i * 26, 1024, w), Paint()..color = ink);
          }
          c
            ..save()
            ..translate(800, 200);
          paintFish(c, 118, ink, ground);
          c.restore();
          void text(String t, TextStyle st, double y) => (TextPainter(
            text: TextSpan(text: t, style: st),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: 480)).paint(c, Offset(64, y));
          text('Tunaa', type(112, weight: 900, width: 112, color: ink, height: 1), 78);
          text(line, type(31, weight: 600, color: ink, height: 1.3), 222);
        }, opaque: true);
      }
    });
  });
}
