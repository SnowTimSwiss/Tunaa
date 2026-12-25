import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/music.dart';
import '../core/tuner.dart';
import '../links.dart';
import '../strings.dart';
import 'controls.dart';
import 'look.dart';
import 'shapes.dart';

const appVersion = '1.0.1';

/// Slides a panel up from the bottom. [builder] runs again on every change.
Future<void> showSheet(
  BuildContext context, {
  required Tuner tuner,
  required Strings strings,
  required String title,
  required Look Function(BuildContext) look,
  required List<Widget> Function(BuildContext, Look) builder,
}) => Navigator.of(context).push(
  PageRouteBuilder<void>(
    opaque: false,
    barrierDismissible: true,
    barrierLabel: strings['close'],
    barrierColor: const Color(0x73000000),
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 160),
    transitionsBuilder: (_, a, _, child) => SlideTransition(
      position: Tween(
        begin: const Offset(0, 1),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
    pageBuilder: (context, _, _) => ListenableBuilder(
      listenable: tuner,
      builder: (context, _) {
        final l = look(context), media = MediaQuery.of(context);
        var drag = 0.0;
        return Align(
          alignment: Alignment.bottomCenter,
          child: Semantics(
            explicitChildNodes: true,
            scopesRoute: true,
            namesRoute: true,
            label: title,
            child: Container(
              constraints: BoxConstraints(maxWidth: 560, maxHeight: media.size.height * 0.88),
              decoration: BoxDecoration(
                color: l.ground,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (_) => drag = 0,
                    onVerticalDragUpdate: (d) => drag += d.delta.dy,
                    onVerticalDragEnd: (d) {
                      if (drag > 60 || (d.primaryVelocity ?? 0) > 500) Navigator.of(context).maybePop();
                    },
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 12, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(title, style: type(28, weight: 800, width: 115, color: l.ink)),
                          ),
                          Tap(
                            label: strings['close'],
                            onTap: () => Navigator.of(context).maybePop(),
                            child: Center(
                              widthFactor: 1,
                              heightFactor: 1,
                              child: GlyphIcon(Glyph.close, color: l.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + media.padding.bottom),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: builder(context, l),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  ),
);

List<Widget> tuningRows(BuildContext context, Tuner tuner, Strings s, Look look) => [
  for (final t in tunings[tuner.instrument]!)
    Tap(
      selected: t == tuner.tuning,
      onTap: () {
        tuner.chooseTuning(t);
        Navigator.of(context).maybePop();
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: t == tuner.tuning ? look.ink : null,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                s.tuning(t),
                style: type(18, weight: 700, color: t == tuner.tuning ? look.ground : look.ink),
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                [for (final m in t.strings) noteName(m, tuner.naming, flats: t.flats)].join(' '),
                textAlign: TextAlign.end,
                style: type(16, weight: 500, color: t == tuner.tuning ? look.ground : look.quiet),
              ),
            ),
          ],
        ),
      ),
    ),
];

List<Widget> settingRows(BuildContext context, Tuner tuner, Strings s, Look look) {
  Widget heading(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 22, 8, 8),
    child: Text(text, style: type(18, weight: 700, color: look.ink)),
  );
  Widget step(Glyph g, String label, int by) => Tap(
    label: label,
    onTap: () => tuner.setA4(tuner.a4 + by),
    child: Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: look.tint(0.12), borderRadius: BorderRadius.circular(18)),
      child: GlyphIcon(g, color: look.ink),
    ),
  );
  Widget link(String text, VoidCallback onTap) => Tap(
    onTap: onTap,
    child: Center(
      widthFactor: 1,
      child: Text(
        text,
        style: type(
          15,
          weight: 600,
          color: look.ink,
        ).copyWith(decoration: TextDecoration.underline, decorationColor: look.ink),
      ),
    ),
  );
  return [
    heading(s['instruments']),
    Row(
      children: [
        for (final i in Instrument.values) ...[
          if (i.index > 0) const SizedBox(width: 8),
          Expanded(
            child: _InstrumentTile(tuner: tuner, instrument: i, name: s.instrument(i), look: look),
          ),
        ],
      ],
    ),
    if (tuner.instruments.length > 1) ...[
      const SizedBox(height: 14),
      Tap(
        selected: tuner.smart,
        onTap: () => tuner.setSmart(!tuner.smart),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 4, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s['smartTitle'], style: type(18, weight: 700, color: look.ink)),
                    const SizedBox(height: 2),
                    Text(s['smartText'], style: type(15, weight: 480, color: look.quiet, height: 1.35)),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Toggle(on: tuner.smart, look: look),
            ],
          ),
        ),
      ),
    ],
    heading(s['a4']),
    Row(
      children: [
        step(Glyph.minus, s['less'], -1),
        Expanded(
          child: Tap(
            label: '${tuner.a4} Hz',
            onTap: () => tuner.setA4(440),
            child: Center(
              child: Text('${tuner.a4} Hz', style: type(26, weight: 800, color: look.ink)),
            ),
          ),
        ),
        step(Glyph.plus, s['more'], 1),
      ],
    ),
    heading(s['naming']),
    Segments(
      options: const {
        NoteNaming.english: 'A B C',
        NoteNaming.german: 'A H C',
        NoteNaming.solfege: 'La Si Do',
      },
      value: tuner.naming,
      onChanged: tuner.setNaming,
      look: look,
    ),
    heading(s['theme']),
    Segments(
      options: {for (final t in ThemeChoice.values) t: s[t.name]},
      value: tuner.theme,
      onChanged: tuner.setTheme,
      look: look,
    ),
    const SizedBox(height: 26),
    _Feedback(tuner: tuner, s: s, look: look),
    const SizedBox(height: 24),
    Text(
      'Tunaa $appVersion',
      textAlign: TextAlign.center,
      style: type(15, weight: 700, color: look.ink),
    ),
    const SizedBox(height: 2),
    Text(
      s['promise'],
      textAlign: TextAlign.center,
      style: type(15, weight: 480, color: look.quiet),
    ),
    Wrap(
      alignment: WrapAlignment.center,
      spacing: 20,
      children: [
        link(s['privacy'], () => tuner.openLink(privacyPage)),
        link(
          s['licences'],
          () => Navigator.of(context).push(
            PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => LicencePage(title: s['licences'], close: s['close'], look: look),
            ),
          ),
        ),
      ],
    ),
  ];
}

/// One instrument, on or off.
class _InstrumentTile extends StatelessWidget {
  const _InstrumentTile({
    required this.tuner,
    required this.instrument,
    required this.name,
    required this.look,
  });
  final Tuner tuner;
  final Instrument instrument;
  final String name;
  final Look look;

  @override
  Widget build(BuildContext context) {
    final on = tuner.instruments.contains(instrument);
    final color = on ? look.ground : look.ink;
    return Tap(
      label: name,
      selected: on,
      onTap: () {
        HapticFeedback.selectionClick();
        tuner.setShown(instrument, !on);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: on ? look.ink : null,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? look.ink : look.tint(0.45), width: 2.5),
        ),
        child: Column(
          children: [
            GlyphIcon(GlyphIcon.ofInstrument(instrument), color: color, size: 30),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(name, style: type(16, weight: 700, color: color)),
            ),
            const SizedBox(height: 4),
            // Keeps its place when off, so nothing jumps.
            Opacity(
              opacity: on ? 1 : 0,
              child: GlyphIcon(Glyph.check, color: color, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

/// Starts a mail. Without a mail app the address is copied instead.
class _Feedback extends StatefulWidget {
  const _Feedback({required this.tuner, required this.s, required this.look});
  final Tuner tuner;
  final Strings s;
  final Look look;

  @override
  State<_Feedback> createState() => _FeedbackState();
}

class _FeedbackState extends State<_Feedback> {
  bool _copied = false;

  Future<void> _open() async {
    if (await widget.tuner.openLink('mailto:$feedbackAddress?subject=Tunaa%20$appVersion')) return;
    await Clipboard.setData(const ClipboardData(text: feedbackAddress));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) => Center(
    child: Pill(
      text: _copied ? widget.s['copied'].replaceFirst('{}', feedbackAddress) : widget.s['feedback'],
      look: widget.look,
      onTap: _open,
    ),
  );
}

class LicencePage extends StatefulWidget {
  const LicencePage({super.key, required this.title, required this.close, required this.look});
  final String title, close;
  final Look look;

  @override
  State<LicencePage> createState() => _LicencePageState();
}

class _LicencePageState extends State<LicencePage> {
  final _texts = <String>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await for (final l in LicenseRegistry.licenses) {
      _texts.add('${l.packages.join(', ')}\n\n${l.paragraphs.map((p) => p.text).join('\n\n')}');
      if (!mounted) return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: widget.look.ground,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(24, padding.top + 8, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(widget.title, style: type(22, weight: 800, color: widget.look.ink)),
                ),
                Tap(
                  label: widget.close,
                  onTap: () => Navigator.of(context).maybePop(),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: GlyphIcon(Glyph.close, color: widget.look.ink),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: EdgeInsets.fromLTRB(24, 8, 24, math.max(24, padding.bottom)),
              itemCount: _texts.length,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: 32),
                child: Text(_texts[i], style: type(13, weight: 450, color: widget.look.quiet, height: 1.4)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
