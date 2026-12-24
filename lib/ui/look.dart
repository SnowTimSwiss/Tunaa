import 'package:flutter/widgets.dart';

import '../core/music.dart';

/// Two colours rule the screen: the ground, which belongs to the instrument
/// and floods green when a string is in tune, and the ink on top of it.
class Look {
  const Look(this.ground, this.ink);
  final Color ground, ink;

  static const _light = {
    Instrument.guitar: Look(Color(0xFFFFB52E), Color(0xFF2B1400)),
    Instrument.bass: Look(Color(0xFF8AA6FF), Color(0xFF0A1140)),
    Instrument.ukulele: Look(Color(0xFFFF9280), Color(0xFF3A0A0B)),
  };
  static const _dark = {
    Instrument.guitar: Look(Color(0xFF241503), Color(0xFFFFBE47)),
    Instrument.bass: Look(Color(0xFF0D1436), Color(0xFFA3B8FF)),
    Instrument.ukulele: Look(Color(0xFF2E0F10), Color(0xFFFFA494)),
  };

  static Look of(Instrument i, {required bool dark, bool inTune = false}) {
    if (inTune) {
      return dark
          ? const Look(Color(0xFF0B5B33), Color(0xFFD6FFE3))
          : const Look(Color(0xFF4FE08A), Color(0xFF04301A));
    }
    return (dark ? _dark : _light)[i]!;
  }

  /// Ink at reduced strength, for fills and lines. Not for text.
  Color tint(double a) => ink.withValues(alpha: a);

  /// Quiet text that still passes contrast on every ground.
  Color get quiet => Color.lerp(ground, ink, 0.82)!;

  static Look lerp(Look a, Look b, double t) =>
      Look(Color.lerp(a.ground, b.ground, t)!, Color.lerp(a.ink, b.ink, t)!);

  @override
  bool operator ==(Object other) => other is Look && other.ground == ground && other.ink == ink;
  @override
  int get hashCode => Object.hash(ground, ink);
}

class LookTween extends Tween<Look> {
  LookTween({super.begin, super.end});
  @override
  Look lerp(double t) => Look.lerp(begin!, end!, t);
}

TextStyle type(double size, {double weight = 600, double width = 100, Color? color, double? height}) =>
    TextStyle(
      inherit: false,
      fontFamily: 'Anybody',
      fontFamilyFallback: const ['TunaaSymbols'],
      fontSize: size,
      height: height ?? 1.2,
      color: color,
      textBaseline: TextBaseline.alphabetic,
      fontVariations: [FontVariation('wght', weight), FontVariation('wdth', width)],
    );
