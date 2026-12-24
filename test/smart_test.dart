import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tunaa/core/music.dart';
import 'package:tunaa/core/smart.dart';

void main() {
  final standard = {for (final i in Instrument.values) i: tunings[i]!.first};

  /// Plays notes (midi, may be fractional) and returns the resulting instrument
  /// and how many notes it took.
  (Instrument, int) play(Instrument start, List<double> notes) {
    final s = SmartSwitcher();
    for (var n = 0; n < notes.length; n++) {
      final hz = 440.0 * math.pow(2, (notes[n] - 69) / 12);
      for (var f = 0; f < 20; f++) {
        final r = s.add(hz, start, standard, 440);
        if (r != null) return (r, n + 1);
      }
      s.add(null, start, standard, 440);
    }
    return (start, notes.length);
  }

  test('own instrument never switches, even badly out of tune', () {
    for (final i in Instrument.values) {
      for (final off in [0.0, -0.9, 0.6, -1.4]) {
        final notes = [for (final s in standard[i]!.strings) s + off];
        expect(play(i, notes).$1, i, reason: '$i $off');
        expect(play(i, notes.reversed.toList()).$1, i, reason: '$i $off reversed');
      }
    }
  });

  test('switches within one or two notes', () {
    expect(play(Instrument.guitar, [28]), (Instrument.bass, 1));
    expect(play(Instrument.guitar, [33]), (Instrument.bass, 1));
    expect(play(Instrument.guitar, [67]), (Instrument.ukulele, 1));
    expect(play(Instrument.guitar, [69]), (Instrument.ukulele, 1));
    expect(play(Instrument.bass, [40, 45]), (Instrument.guitar, 2));
    expect(play(Instrument.bass, [64]).$1, isNot(Instrument.bass));
    expect(play(Instrument.ukulele, [40]).$1, isNot(Instrument.ukulele));
    expect(play(Instrument.ukulele, [45]), (Instrument.guitar, 1));
    expect(play(Instrument.ukulele, [28]), (Instrument.bass, 1));
  });

  test('what was tuned before does not hold a switch back', () {
    for (final from in Instrument.values) {
      final before = [for (final s in standard[from]!.strings) s.toDouble()];
      // The string that is farthest from anything the old instrument has.
      final (to, note) = switch (from) {
        Instrument.guitar => (Instrument.bass, 28.0),
        Instrument.bass => (Instrument.ukulele, 69.0),
        Instrument.ukulele => (Instrument.guitar, 45.0),
      };
      expect(play(from, [...before, note]), (to, before.length + 1));
    }
  });

  test('one ambiguous note does not switch', () {
    expect(play(Instrument.guitar, [38]).$1, Instrument.guitar); // drop D
    expect(play(Instrument.bass, [40]).$1, Instrument.bass); // octave of E
    expect(play(Instrument.ukulele, [64]).$1, Instrument.ukulele);
    expect(play(Instrument.guitar, [64]).$1, Instrument.guitar);
  });
}
