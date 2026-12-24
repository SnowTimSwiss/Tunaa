import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/music.dart';
import '../core/tuner.dart';
import '../strings.dart';
import 'controls.dart';
import 'look.dart';
import 'motion.dart';
import 'shapes.dart';
import 'sheets.dart';
import 'stage.dart';

class Home extends StatefulWidget {
  const Home({super.key, required this.tuner, required this.strings});
  final Tuner tuner;
  final Strings strings;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Motion _motion = Motion(tuner, this);
  double _swipe = 0;

  Tuner get tuner => widget.tuner;
  Strings get s => widget.strings;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    tuner.stringDone.addListener(_onString);
    tuner.allDone.addListener(HapticFeedback.heavyImpact);
    unawaited(tuner.resume());
  }

  void _onString() => HapticFeedback.mediumImpact();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // "inactive" also happens behind permission dialogs; keep listening there.
    if (state == AppLifecycleState.resumed) unawaited(tuner.resume());
    if (state == AppLifecycleState.paused) unawaited(tuner.pause());
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    tuner.stringDone.removeListener(_onString);
    tuner.allDone.removeListener(HapticFeedback.heavyImpact);
    _motion.dispose();
    super.dispose();
  }

  bool _dark(BuildContext context) => switch (tuner.theme) {
    ThemeChoice.system => MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    ThemeChoice.dark => true,
    ThemeChoice.light => false,
  };

  void _sheet(String title, List<Widget> Function(BuildContext, Tuner, Strings, Look) rows) => showSheet(
    context,
    tuner: tuner,
    strings: s,
    title: title,
    look: (c) => Look.of(tuner.instrument, dark: _dark(c)),
    builder: (c, look) => rows(c, tuner, s, look),
  );

  void _step(int by) {
    final i = tuner.instrument.index + by;
    if (i >= 0 && i < Instrument.values.length) {
      HapticFeedback.selectionClick();
      tuner.chooseInstrument(Instrument.values[i]);
    }
  }

  @override
  Widget build(BuildContext context) {
    _motion.reduced = MediaQuery.disableAnimationsOf(context);
    return ListenableBuilder(
      listenable: tuner,
      builder: (context, _) {
        final dark = _dark(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
            statusBarColor: const Color(0x00000000),
            systemNavigationBarColor: const Color(0x00000000),
            systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
          ),
          child: TweenAnimationBuilder<Look>(
            tween: LookTween(
              end: Look.of(tuner.instrument, dark: dark, inTune: tuner.inTune),
            ),
            duration: const Duration(milliseconds: 180),
            builder: (context, look, _) => ColoredBox(
              color: look.ground,
              child: SafeArea(minimum: const EdgeInsets.only(bottom: 12), child: _layout(look)),
            ),
          ),
        );
      },
    );
  }

  bool get _needsMic => tuner.mic == Mic.ask || tuner.mic == Mic.blocked || tuner.mic == Mic.failed;

  Widget _layout(Look look) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth > box.maxHeight * 1.15;
      final hero = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _swipe = 0,
        onHorizontalDragUpdate: (d) => _swipe += d.delta.dx,
        onHorizontalDragEnd: (_) {
          if (_swipe.abs() > 50) _step(_swipe < 0 ? 1 : -1);
        },
        child: _needsMic
            ? _MicCard(tuner: tuner, s: s, look: look)
            : _Reading(tuner: tuner, motion: _motion, s: s, look: look),
      );
      final strings = _StringBoard(tuner: tuner, motion: _motion, s: s, look: look);
      final bottom = [
        if (!_needsMic) _ContextRow(tuner: tuner, s: s, look: look),
        const SizedBox(height: 8),
        _Switcher(tuner: tuner, s: s, look: look),
      ];
      final top = _TopBar(
        tuner: tuner,
        s: s,
        look: look,
        onTuning: () => _sheet(s['tuning'], tuningRows),
        onSettings: () => _sheet(s['settings'], settingRows),
      );
      if (wide) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(child: hero),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  children: [
                    top,
                    if (_needsMic) const Spacer() else Expanded(child: strings),
                    ...bottom,
                  ],
                ),
              ),
            ],
          ),
        );
      }
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                top,
                Expanded(flex: 11, child: hero),
                if (!_needsMic) Expanded(flex: 8, child: strings),
                ...bottom,
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.tuner,
    required this.s,
    required this.look,
    required this.onTuning,
    required this.onSettings,
  });
  final Tuner tuner;
  final Strings s;
  final Look look;
  final VoidCallback onTuning, onSettings;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Align(
          alignment: Alignment.centerLeft,
          child: Tap(
            label: '${s['tuning']}: ${s.tuning(tuner.tuning)}',
            onTap: onTuning,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      s.tuning(tuner.tuning),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: type(20, weight: 750, color: look.ink),
                    ),
                  ),
                  const SizedBox(width: 6),
                  GlyphIcon(Glyph.chevron, color: look.ink, size: 20),
                ],
              ),
            ),
          ),
        ),
      ),
      Tap(
        label: s['settings'],
        onTap: onSettings,
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: GlyphIcon(Glyph.sliders, color: look.ink, size: 26),
        ),
      ),
    ],
  );
}

/// Note, advice and the swimming fish.
class _Reading extends StatelessWidget {
  const _Reading({required this.tuner, required this.motion, required this.s, required this.look});
  final Tuner tuner;
  final Motion motion;
  final Strings s;
  final Look look;

  @override
  Widget build(BuildContext context) {
    final string = tuner.activeString ?? tuner.lockedString;
    final t = tuner.tuning;
    final name = string == null ? null : noteName(t.strings[string], tuner.naming, flats: t.flats);
    return Column(
      children: [
        Expanded(
          flex: 5,
          child: Center(
            child: name == null
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      s['play'],
                      textAlign: TextAlign.center,
                      style: type(44, weight: 850, width: 118, color: look.ink, height: 1.05),
                    ),
                  )
                : Semantics(
                    label: name,
                    excludeSemantics: true,
                    child: FittedBox(
                      child: TweenAnimationBuilder<double>(
                        // The letter takes a deep breath when it is right.
                        tween: Tween(end: tuner.inTune ? 150 : 100),
                        duration: Duration(milliseconds: motion.reduced ? 0 : 260),
                        curve: Curves.easeOutBack,
                        builder: (_, w, _) => Padding(
                          // Capitals only: trim the line box down to the letter.
                          padding: const EdgeInsets.only(top: 34),
                          child: Text(
                            name,
                            textScaler: TextScaler.noScaling,
                            style: type(
                              230,
                              weight: 900,
                              width: w.clamp(50, 150),
                              color: look.ink,
                              height: 0.80,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
        SizedBox(
          height: 74,
          child: _Advice(tuner: tuner, motion: motion, s: s, look: look),
        ),
        Expanded(
          flex: 3,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 84, maxHeight: 170),
            child: Stage(motion: motion, tuner: tuner, look: look),
          ),
        ),
      ],
    );
  }
}

/// "Higher / 12 cents flat". Updated a few times a second so it can be read.
class _Advice extends StatefulWidget {
  const _Advice({required this.tuner, required this.motion, required this.s, required this.look});
  final Tuner tuner;
  final Motion motion;
  final Strings s;
  final Look look;

  @override
  State<_Advice> createState() => _AdviceState();
}

class _AdviceState extends State<_Advice> {
  Timer? _timer;
  int _shown = 0;

  @override
  void initState() {
    super.initState();
    _shown = widget.tuner.cents.round();
    widget.motion.addListener(_onMotion);
  }

  void _onMotion() {
    if (_timer?.isActive ?? false) return;
    final c = widget.tuner.cents.round();
    if (c == _shown) return;
    setState(() => _shown = c);
    _timer = Timer(const Duration(milliseconds: 120), () {});
  }

  @override
  void didUpdateWidget(_Advice old) {
    super.didUpdateWidget(old);
    if (old.tuner.activeString != widget.tuner.activeString) _shown = widget.tuner.cents.round();
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.motion.removeListener(_onMotion);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tuner, s = widget.s;
    if (!t.sounding) return const SizedBox.shrink();
    final close = _shown.abs() <= Tuner.inTuneCents;
    final advice = t.inTune ? s['good'] : (close ? s['exact'] : s[_shown < 0 ? 'up' : 'down']);
    return Semantics(
      liveRegion: true,
      label: t.inTune ? s['good'] : advice,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(advice, style: type(32, weight: 800, width: 115, color: widget.look.ink, height: 1.1)),
            // Always present, so nothing jumps.
            Text(
              t.inTune || close ? ' ' : s.cents(_shown),
              style: type(17, weight: 550, color: widget.look.quiet, height: 1.3),
            ),
          ],
        ),
      ),
    );
  }
}

class _MicCard extends StatelessWidget {
  const _MicCard({required this.tuner, required this.s, required this.look});
  final Tuner tuner;
  final Strings s;
  final Look look;

  @override
  Widget build(BuildContext context) {
    final (text, button) = switch (tuner.mic) {
      Mic.blocked => (s['micBlocked'], s['micSettings']),
      Mic.failed => (s['micFailed'], s['retry']),
      _ => (s['micText'], s['micButton']),
    };
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: 84, width: 150, child: CustomPaint(painter: _BigFish(look))),
            const SizedBox(height: 16),
            Text(
              s['micTitle'],
              textAlign: TextAlign.center,
              style: type(34, weight: 850, width: 112, color: look.ink, height: 1.08),
            ),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: type(17, weight: 500, color: look.quiet, height: 1.4),
            ),
            const SizedBox(height: 20),
            Pill(
              text: button,
              look: look,
              filled: true,
              big: true,
              onTap: tuner.mic == Mic.failed ? tuner.retryMic : tuner.askForMic,
            ),
          ],
        ),
      ),
    );
  }
}

class _BigFish extends CustomPainter {
  const _BigFish(this.look);
  final Look look;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2 + 13, size.height / 2);
    paintFish(canvas, 46, look.ink, look.ground);
  }

  @override
  bool shouldRepaint(_BigFish old) => old.look != look;
}

class _StringBoard extends StatelessWidget {
  const _StringBoard({required this.tuner, required this.motion, required this.s, required this.look});
  final Tuner tuner;
  final Motion motion;
  final Strings s;
  final Look look;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final midi = tuner.tuning.strings, n = midi.length;
      // Bass and ukulele strings stay together instead of spreading out.
      final width = math.min(box.maxWidth, n * 84.0), slot = width / n;
      final size = math.min(slot - 4, 60.0);
      final active = tuner.activeString;
      return Center(
        child: SizedBox(
          width: width,
          child: CustomPaint(
            painter: StringsPainter(
              motion: motion,
              look: look,
              midi: midi,
              active: active ?? (tuner.playingTone ? tuner.lockedString : null),
              locked: tuner.lockedString,
              bottom: size + 2,
            ),
            child: Row(
              children: [
                for (var i = 0; i < n; i++)
                  Expanded(
                    child: Tap(
                      label: [
                        s['string'].replaceFirst('{}', '${n - i}'),
                        noteName(midi[i], tuner.naming, flats: tuner.tuning.flats),
                        if (tuner.tuned.contains(i)) s['tuned'],
                        if (tuner.lockedString == i) s['locked'],
                      ].join(', '),
                      selected: tuner.lockedString == i,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        tuner.toggleLock(i);
                      },
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: _Peg(
                          size: size,
                          text: noteName(midi[i], tuner.naming, flats: tuner.tuning.flats),
                          look: look,
                          tuned: tuner.tuned.contains(i),
                          active: i == active || i == tuner.lockedString,
                          dim: tuner.lockedString != null && tuner.lockedString != i,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Peg extends StatelessWidget {
  const _Peg({
    required this.size,
    required this.text,
    required this.look,
    required this.tuned,
    required this.active,
    required this.dim,
  });
  final double size;
  final String text;
  final Look look;
  final bool tuned, active, dim;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: dim ? 0.55 : 1,
    child: SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: tuned ? look.ink : Color.lerp(look.ground, look.ink, 0.14),
          border: Border.all(color: active ? look.ink : look.tint(0), width: 3.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Text(
                    text,
                    textScaler: TextScaler.noScaling,
                    style: type(22, weight: 800, color: tuned ? look.ground : look.ink, height: 1.1),
                  ),
                ),
              ),
            ),
            if (tuned) GlyphIcon(Glyph.check, color: look.ground, size: 14),
          ],
        ),
      ),
    ),
  );
}

/// One line below the strings that always holds the one useful next thing.
class _ContextRow extends StatelessWidget {
  const _ContextRow({required this.tuner, required this.s, required this.look});
  final Tuner tuner;
  final Strings s;
  final Look look;

  @override
  Widget build(BuildContext context) {
    final from = tuner.switchedFrom;
    Widget text(String t, {double weight = 520}) => Text(
      t,
      textAlign: TextAlign.center,
      style: type(16, weight: weight, color: weight > 600 ? look.ink : look.quiet),
    );
    final List<Widget> children;
    if (tuner.lockedString != null) {
      children = [
        Flexible(
          child: Pill(
            text: s[tuner.playingTone ? 'stop' : 'tone'],
            glyph: tuner.playingTone ? Glyph.stop : Glyph.speaker,
            filled: tuner.playingTone,
            look: look,
            onTap: tuner.playingTone ? tuner.stopTone : tuner.playTone,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Pill(text: s['allStrings'], look: look, onTap: () => tuner.toggleLock(tuner.lockedString!)),
        ),
      ];
    } else if (from != null) {
      children = [
        Flexible(child: Semantics(liveRegion: true, child: text(s.heard(tuner.instrument), weight: 700))),
        const SizedBox(width: 12),
        Pill(text: s['undo'], look: look, onTap: tuner.undoSwitch),
      ];
    } else if (tuner.complete) {
      children = [Flexible(child: Semantics(liveRegion: true, child: text(s['allGood'], weight: 750)))];
    } else {
      children = [Flexible(child: text(s['hint']))];
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: children),
    );
  }
}

class _Switcher extends StatelessWidget {
  const _Switcher({required this.tuner, required this.s, required this.look});
  final Tuner tuner;
  final Strings s;
  final Look look;

  @override
  Widget build(BuildContext context) {
    Widget item(Glyph g, String label, bool on) {
      final color = on ? look.ground : look.ink;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GlyphIcon(g, color: color, size: 30),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: type(14, weight: 700, color: color)),
            ),
          ],
        ),
      );
    }

    final radius = BorderRadius.circular(22);
    return SizedBox(
      height: 76,
      child: Row(
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(color: look.tint(0.12), borderRadius: radius),
              child: Stack(
                children: [
                  AnimatedAlign(
                    alignment: Alignment(tuner.instrument.index - 1.0, 0),
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: FractionallySizedBox(
                      widthFactor: 1 / 3,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: look.ink, borderRadius: radius),
                      ),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final i in Instrument.values)
                        Expanded(
                          child: Tap(
                            label: s.instrument(i),
                            selected: i == tuner.instrument,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              tuner.chooseInstrument(i);
                            },
                            child: item(GlyphIcon.ofInstrument(i), s.instrument(i), i == tuner.instrument),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: Tap(
              label: s['smartTitle'],
              hint: s['smartText'],
              selected: tuner.smart,
              onTap: () {
                HapticFeedback.selectionClick();
                tuner.setSmart(!tuner.smart);
              },
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: tuner.smart ? look.ink : null,
                  borderRadius: radius,
                  border: Border.all(color: tuner.smart ? look.ink : look.tint(0.45), width: 2.5),
                ),
                child: item(Glyph.smart, s['smart'], tuner.smart),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
