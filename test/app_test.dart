import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tunaa/core/music.dart';
import 'package:tunaa/core/pitch.dart';
import 'package:tunaa/core/tuner.dart';
import 'package:tunaa/native.dart';
import 'package:tunaa/links.dart';
import 'package:tunaa/strings.dart';
import 'package:tunaa/ui/motion.dart';
import 'package:tunaa/ui/sheets.dart';
import 'package:tunaa/ui/stage.dart';

import 'fake_native.dart';
import 'synth.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('tunes a whole guitar', (tester) async {
    final app = await Rig.start(tester);
    expect(find.text('Spiel eine Saite'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await app.pluckMidi(app.tuner.tuning.strings[i], cents: 1);
      expect(app.tuner.activeString, i);
      expect(app.tuner.inTune, isTrue, reason: 'string $i at ${app.tuner.cents}');
      expect(find.text('Stimmt!'), findsOneWidget);
      await app.play(silence(.2));
    }
    expect(app.tuner.complete, isTrue);
    expect(app.tuner.allDone.value, 1);
    await app.settle();
    expect(find.text('Alles gestimmt. Viel Spass!'), findsOneWidget);
  });

  testWidgets('hears the next note after absolute silence and a hard cut', (tester) async {
    final app = await Rig.start(tester);
    for (final (midi, string) in [(45, 1), (50, 2), (45, 1)]) {
      await app.pluckMidi(midi, seconds: 1.5, level: .4);
      expect(app.tuner.activeString, string);
      expect(app.tuner.inTune, isTrue);
      await app.play(silence(3, noise: 0));
      expect(app.tuner.sounding, isFalse);
    }
    await app.settle();
  });

  testWidgets('says which way to turn', (tester) async {
    final app = await Rig.start(tester);
    await app.pluckMidi(45, cents: -24);
    expect(find.text('Höher'), findsOneWidget);
    expect(app.tuner.cents, closeTo(-24, 2));
    expect(app.tuner.tuned, isEmpty);
    await app.settle();
    await app.pluckMidi(45, cents: 31);
    expect(find.text('Tiefer'), findsOneWidget);
    await app.settle();
  });

  testWidgets('smart switch goes to bass, and undo sticks', (tester) async {
    final app = await Rig.start(tester);
    await app.pluckMidi(28);
    expect(app.tuner.instrument, Instrument.bass);
    expect(app.native.saved['instrument'], 'bass');
    expect(find.text('Bass erkannt'), findsOneWidget);
    await tester.tap(find.text('Zurück'));
    await tester.pump();
    expect(app.tuner.instrument, Instrument.guitar);
    expect(app.tuner.smart, isFalse);
    await app.play(silence(.5));
    await app.pluckMidi(28);
    expect(app.tuner.instrument, Instrument.guitar);
    await app.settle();
  });

  testWidgets('smart switch goes to bass right after tuning a guitar', (tester) async {
    final app = await Rig.start(tester);
    for (final m in [45, 50]) {
      await app.pluckMidi(m, seconds: .6);
      await app.play(silence(1.2));
    }
    await app.pluckMidi(28, seconds: .6);
    expect(app.tuner.instrument, Instrument.bass);
    await app.settle();
  });

  testWidgets('smart switch finds the ukulele and then the guitar again', (tester) async {
    final app = await Rig.start(tester);
    for (final m in [67, 60, 64, 69]) {
      await app.pluckMidi(m, seconds: .6);
      await app.play(silence(.3));
    }
    expect(app.tuner.instrument, Instrument.ukulele);
    for (final m in [40, 45]) {
      await app.pluckMidi(m, seconds: .6);
      await app.play(silence(.3));
    }
    expect(app.tuner.instrument, Instrument.guitar);
    await app.settle();
  });

  testWidgets('a locked string ignores the others, plays its tone, and listens again', (tester) async {
    final app = await Rig.start(tester);
    await tester.tap(find.bySemanticsLabel(RegExp('^Saite 6, E')));
    await tester.pump();
    expect(app.tuner.lockedString, 0);
    await app.pluckMidi(28); // a bass E must not switch anything now
    expect(app.tuner.instrument, Instrument.guitar);
    expect(app.tuner.activeString, 0);

    await tester.tap(find.text('Ton anhören'));
    await tester.pump();
    expect(app.native.log.last, startsWith('play'));
    expect(app.native.listening, isFalse);
    expect(find.text('Stopp'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(app.native.listening, isTrue);
    expect(app.tuner.mic, Mic.listening);

    await tester.tap(find.text('Alle Saiten'));
    await tester.pump();
    expect(app.tuner.lockedString, isNull);
    await app.settle();
  });

  testWidgets('asks for the microphone, and points to settings when blocked', (tester) async {
    final app = await Rig.start(tester, permission: MicPermission.denied);
    expect(app.native.listening, isFalse);
    app.native.answer = MicPermission.blocked;
    await tester.tap(find.text('Mikrofon erlauben'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Einstellungen öffnen'));
    expect(app.native.log, contains('settings'));
    // The user comes back having allowed it.
    app.native.permission = MicPermission.granted;
    await app.tuner.resume();
    await tester.pump();
    expect(app.native.listening, isTrue);
    expect(find.text('Spiel eine Saite'), findsOneWidget);
  });

  testWidgets('a busy microphone can be retried; a lost one reopens', (tester) async {
    final app = await Rig.start(tester, rate: null);
    expect(find.textContaining('besetzt'), findsOneWidget);
    app.native.rate = 44100;
    await tester.tap(find.text('Nochmal versuchen'));
    await tester.pump();
    expect(app.tuner.mic, Mic.listening);
    app.native.log.clear();
    app.native.onMicLost!();
    await tester.pump();
    expect(app.native.log, contains('start'));
    expect(app.tuner.mic, Mic.listening);
  });

  testWidgets('releases the microphone in the background', (tester) async {
    final app = await Rig.start(tester);
    final b = tester.binding;
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      b.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(app.native.listening, isFalse);
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      b.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(app.native.listening, isTrue);
  });

  testWidgets('feedback starts a mail, or copies the address', (tester) async {
    final app = await Rig.start(tester);
    await tester.tap(find.bySemanticsLabel('Einstellungen'));
    await tester.pumpAndSettle();
    final button = find.text('Feedback geben');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(app.native.log.last, 'mailto:$feedbackAddress?subject=Tunaa%20$appVersion');
    expect(button, findsOneWidget);

    // The clipboard belongs to the phone, so the test has to stand in for it.
    Object? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'];
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.ensureVisible(find.text('Datenschutz'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Datenschutz'));
    expect(app.native.log.last, privacyPage);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();

    app.native.canOpen = false;
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(copied, feedbackAddress);
    expect(find.text('Kopiert: $feedbackAddress'), findsOneWidget);
  });

  testWidgets('instruments can be hidden, but never all of them', (tester) async {
    final app = await Rig.start(tester);
    final hero = find.bySemanticsLabel('Ukulele');
    expect(hero, findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Einstellungen'));
    await tester.pumpAndSettle();
    Future<void> toggle(String name) async {
      await tester.tap(find.bySemanticsLabel(name).last);
      await tester.pumpAndSettle();
    }

    // Hiding the current one moves on to the next.
    await toggle('Gitarre');
    expect(app.tuner.instrument, Instrument.bass);
    await toggle('Ukulele');
    await toggle('Bass');
    expect(app.tuner.instruments, [Instrument.bass]);
    expect(find.text('Smart-Switch'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(hero, findsNothing);

    // Smart switch leaves hidden instruments alone.
    await app.pluckMidi(67);
    expect(app.tuner.instrument, Instrument.bass);
    await app.settle();

    final again = Tuner(app.native);
    await again.loadSettings();
    expect((again.instruments.single, again.instrument), (Instrument.bass, Instrument.bass));
    again.setShown(Instrument.guitar, true);
    expect(again.instruments, [Instrument.guitar, Instrument.bass]);
  });

  testWidgets('smart switch only picks from the shown instruments', (tester) async {
    final app = await Rig.start(tester, saved: {'hidden': 'bass'});
    await app.pluckMidi(28);
    expect(app.tuner.instrument, Instrument.guitar);
    await app.play(silence(1.2));
    await app.pluckMidi(67);
    expect(app.tuner.instrument, Instrument.ukulele);
    await app.settle();
  });

  test('a wobble only delays the tick a little, a wrong note never gets one', () {
    // Frames until the string counts as in tune, repeating [cents].
    int? frames(List<double> cents) {
      final tuner = Tuner(FakeNative());
      for (var n = 0; n < 200; n++) {
        final hz = 110 * math.pow(2, cents[n % cents.length] / 1200).toDouble();
        tuner.onFrame(PitchFrame(hz, .95, .1));
        if (tuner.inTune) return n + 1;
      }
      return null;
    }

    expect(frames([0]), lessThanOrEqualTo(10));
    // Six readings right, then three just outside, over and over.
    expect(frames([1, 1, 1, 1, 1, 1, 4.5, 4.5, 4.5]), lessThanOrEqualTo(20));
    expect(frames([4.2]), isNull);
    expect(frames([-6, -4]), isNull);
  });

  test('version numbers agree', () {
    // 1.2.3 is build 10203, so the build number always rises with the version.
    final [major, minor, patch] = appVersion.split('.').map(int.parse).toList();
    final build = major * 10000 + minor * 100 + patch;
    expect(File('pubspec.yaml').readAsStringSync(), contains('\nversion: $appVersion+$build\n'));
  });

  testWidgets('settings and tunings are saved and restored', (tester) async {
    final app = await Rig.start(tester);
    await tester.tap(find.text('Standard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Drop D'));
    await tester.pumpAndSettle();
    expect(app.tuner.tuning.id, 'dropD');

    await tester.tap(find.bySemanticsLabel('Einstellungen'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Tiefer'));
    await tester.tap(find.text('A B C'));
    await tester.ensureVisible(find.text('Dunkel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dunkel'));
    await tester.pumpAndSettle();
    final again = Tuner(app.native);
    await again.loadSettings();
    expect(
      (again.tuning.id, again.a4, again.naming, again.theme),
      ('dropD', 439, NoteNaming.english, ThemeChoice.dark),
    );
  });

  testWidgets('the number swims along and the wake shows a string being tuned', (tester) async {
    final app = await Rig.start(tester);
    for (final off in [-40.0, -25.0, -10.0]) {
      await app.pluckMidi(50, cents: off, seconds: .5, level: .3);
    }
    final motion = tester.widget<Stage>(find.byType(Stage)).motion;
    expect(motion.shownCents, closeTo(-10, 2));
    expect(motion.trail.first.position, closeTo(Motion.place(-40), .05));
    expect(motion.trail.last.position, closeTo(Motion.place(-10), .05));
    await app.settle();
    await tester.pumpAndSettle();
    expect(motion.trail, isEmpty);
  });

  testWidgets('no frames are drawn while nothing plays', (tester) async {
    final app = await Rig.start(tester);
    await app.pluckMidi(45);
    await app.settle();
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  // Overflow errors fail these by themselves.
  for (final (name, size, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('small phone, huge text', const Size(320, 568), 2.0),
    ('normal phone, huge text', const Size(390, 844), 2.0),
    ('phone sideways', const Size(740, 360), 1.0),
    ('tablet', const Size(1024, 1366), 1.0),
    ('split screen', const Size(400, 420), 1.0),
  ]) {
    testWidgets('fits on a $name in every language', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      for (final l in Strings.languages) {
        await tester.pumpWidget(const SizedBox());
        final app = await Rig.start(tester, language: l, saved: {'tuning.guitar': 'seven'});
        await app.pluckMidi(45, cents: -20, seconds: .4);
        await app.pluckMidi(28, seconds: .4); // toast with undo
        app.tuner.toggleLock(0);
        await tester.pump();
        await tester.tap(find.bySemanticsLabel(app.strings['settings']));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel(app.strings['close']).last);
        await app.settle();
        await tester.pumpWidget(const SizedBox());
        await Rig.start(tester, language: l, permission: MicPermission.denied);
      }
    });
  }

  test('every language has every text', () {
    for (final l in Strings.languages) {
      final s = Strings(l);
      for (final i in Instrument.values) {
        expect(s.heard(i), isNot(contains('{}')));
        for (final t in tunings[i]!) {
          expect(s.tuning(t), isNotEmpty);
        }
      }
    }
  });
}
