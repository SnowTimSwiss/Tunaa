import 'package:flutter/widgets.dart';

import 'look.dart';
import 'shapes.dart';

/// A tappable area: at least 48 high, dips slightly when pressed.
class Tap extends StatefulWidget {
  const Tap({super.key, required this.onTap, required this.child, this.label, this.selected, this.hint});
  final VoidCallback onTap;
  final Widget child;
  final String? label, hint;
  final bool? selected;

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false, _focused = false;

  void _set(bool v) => setState(() => _down = v);

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      label: widget.label,
      hint: widget.hint,
      selected: widget.selected,
      excludeSemantics: widget.label != null,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _set(true),
          onTapUp: (_) => _set(false),
          onTapCancel: () => _set(false),
          onTap: widget.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: AnimatedScale(
              scale: _down ? 0.94 : (_focused ? 1.06 : 1),
              duration: const Duration(milliseconds: 90),
              child: widget.child,
            ),
          ),
        ),
      ),
    ),
  );
}

class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.text,
    required this.onTap,
    required this.look,
    this.glyph,
    this.filled = false,
    this.big = false,
  });
  final String text;
  final VoidCallback onTap;
  final Look look;
  final Glyph? glyph;
  final bool filled, big;

  @override
  Widget build(BuildContext context) {
    final color = filled ? look.ground : look.ink;
    return Tap(
      onTap: onTap,
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Container(
          constraints: BoxConstraints(minHeight: big ? 60 : 44),
          padding: EdgeInsets.symmetric(horizontal: big ? 28 : 18, vertical: 8),
          decoration: BoxDecoration(
            color: filled ? look.ink : look.tint(0.12),
            borderRadius: BorderRadius.circular(30),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (glyph != null) ...[GlyphIcon(glyph!, color: color, size: 20), const SizedBox(width: 8)],
              Flexible(
                child: Text(text, style: type(big ? 19 : 16, weight: 700, color: color)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Picks one of a few options.
class Segments<T> extends StatelessWidget {
  const Segments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.look,
  });
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  final Look look;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: look.tint(0.12), borderRadius: BorderRadius.circular(18)),
    padding: const EdgeInsets.all(4),
    child: Row(
      children: [
        for (final e in options.entries)
          Expanded(
            child: Tap(
              onTap: () => onChanged(e.key),
              selected: e.key == value,
              child: Container(
                alignment: Alignment.center,
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                decoration: BoxDecoration(
                  color: e.key == value ? look.ink : null,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  e.value,
                  textAlign: TextAlign.center,
                  style: type(16, weight: 650, color: e.key == value ? look.ground : look.ink),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class Toggle extends StatelessWidget {
  const Toggle({super.key, required this.on, required this.look});
  final bool on;
  final Look look;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 160),
    width: 60,
    height: 36,
    padding: const EdgeInsets.all(4),
    alignment: on ? Alignment.centerRight : Alignment.centerLeft,
    decoration: BoxDecoration(
      color: on ? look.ink : look.tint(0.14),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: look.ink, width: 2),
    ),
    child: Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(color: on ? look.ground : look.ink, shape: BoxShape.circle),
    ),
  );
}
