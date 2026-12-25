// Renders the real app, fed with real audio, into PNG files:
//   flutter test tool/screenshots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunaa/native.dart';

import '../test/fake_native.dart';

Future<void> shoot(WidgetTester tester, String name) async {
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  final size = tester.view.physicalSize;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & size);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/shots/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(loadFonts);

  void shotOn(
    String name,
    Future<void> Function(Rig) act, {
    String lang = 'de',
    Map<String, String> saved = const {},
    MicPermission permission = MicPermission.granted,
    Size size = const Size(1080, 1920),
    double ratio = 2.6,
  }) => testWidgets(name, (tester) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    final app = await Rig.start(tester, language: lang, saved: saved, permission: permission);
    await act(app);
    await shoot(tester, name);
    await app.settle();
  });

  // Google Play wants 9:16. 6.9" iPhone and 13" iPad are the sizes App Store
  // Connect asks for.
  const all = ['de', 'en', 'fr', 'it', 'es'], apple = ['de', 'en'];
  for (final (device, size, ratio, languages) in const [
    ('', Size(1080, 1920), 2.6, all),
    ('tablet/', Size(1440, 2560), 1.8, all),
    ('iphone/', Size(1320, 2868), 3.0, apple),
    ('ipad/', Size(2064, 2752), 2.0, apple),
  ]) {
    void shot(
      String name,
      Future<void> Function(Rig) act, {
      required String lang,
      Map<String, String> saved = const {},
    }) => shotOn('$device$name', act, lang: lang, saved: saved, size: size, ratio: ratio);
    for (final l in languages) {
      shot('$l-1-flat', lang: l, (a) async {
        for (final m in [40, 45]) {
          await a.pluckMidi(m, seconds: .7);
        }
        for (var c = -44.0; c <= -14; c += 5) {
          await a.pluckMidi(50, cents: c, seconds: .4, level: .3);
        }
      });
      shot('$l-2-tuned', lang: l, (a) async {
        for (final m in [40, 45, 50, 55]) {
          await a.pluckMidi(m, seconds: .8, level: .3);
        }
      });
      shot('$l-3-smart', lang: l, (a) async {
        await a.pluckMidi(33, cents: 9, seconds: .7, level: .3);
      });
      shot('$l-4-ukulele', lang: l, saved: {'instrument': 'ukulele'}, (a) async {
        await a.pluckMidi(67, seconds: .7);
        await a.pluckMidi(60, cents: 22, seconds: .6, level: .3);
      });
      shot('$l-5-tunings', lang: l, (a) async {
        await a.tester.tap(find.text(a.strings['standard']));
        await a.tester.pumpAndSettle();
      });
      shot('$l-6-dark', lang: l, saved: {'theme': 'dark', 'instrument': 'bass'}, (a) async {
        await a.pluckMidi(28, seconds: .7);
        await a.pluckMidi(38, cents: -31, seconds: .6, level: .3);
      });
    }
  }
  shotOn('x-idle', (a) async {});
  shotOn('x-mic', permission: MicPermission.denied, (a) async {});
  shotOn('x-locked', (a) async {
    a.tuner.toggleLock(2);
    await a.pluckMidi(50, cents: 5, seconds: .6);
  });
  shotOn('x-settings', saved: {'instrument': 'ukulele'}, (a) async {
    await a.tester.tap(find.bySemanticsLabel('Einstellungen'));
    await a.tester.pumpAndSettle();
  });
  shotOn('x-settings-end', (a) async {
    await a.tester.tap(find.bySemanticsLabel('Einstellungen'));
    await a.tester.pumpAndSettle();
    await a.tester.ensureVisible(find.text('Datenschutz'));
    await a.tester.pumpAndSettle();
  });
  shotOn('x-settings-one', saved: {'hidden': 'bass,ukulele'}, (a) async {
    await a.tester.tap(find.bySemanticsLabel('Einstellungen'));
    await a.tester.pumpAndSettle();
  });
  shotOn('x-two', saved: {'hidden': 'ukulele'}, (a) async {
    await a.pluckMidi(33, seconds: .8, level: .3);
  });
  shotOn('x-one', saved: {'hidden': 'bass,ukulele'}, (a) async {
    await a.pluckMidi(45, cents: -6, seconds: .8, level: .3);
  });
  shotOn(
    'x-seven-flats',
    saved: {'tuning.guitar': 'halfDown', 'naming': 'english'},
    size: const Size(750, 1334),
    ratio: 2,
    (a) async {
      await a.pluckMidi(39, cents: -3.8, seconds: .7, level: .2);
    },
  );
  shotOn('x-dark-tuned', saved: {'theme': 'dark'}, (a) async {
    await a.pluckMidi(40, seconds: .8, level: .3);
  });
  shotOn('x-wide', size: const Size(2000, 1000), ratio: 2.5, (a) async {
    await a.pluckMidi(59, cents: -9, seconds: .6, level: .3);
  });
}
