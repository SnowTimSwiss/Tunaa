import 'dart:math' as math;

/// How note names are written.
enum NoteNaming { english, german, solfege }

enum Instrument { guitar, bass, ukulele }

double midiToHz(int midi, double a4) => a4 * math.pow(2, (midi - 69) / 12).toDouble();

/// Distance from [target] to [hz] in cents. Positive means [hz] is sharp.
double centsBetween(double hz, double target) => 1200 * math.log(hz / target) / math.ln2;

const _sharps = ['C', 'C♯', 'D', 'D♯', 'E', 'F', 'F♯', 'G', 'G♯', 'A', 'A♯', 'B'];
const _flats = ['C', 'D♭', 'D', 'E♭', 'E', 'F', 'G♭', 'G', 'A♭', 'A', 'B♭', 'B'];
const _deSharps = ['C', 'Cis', 'D', 'Dis', 'E', 'F', 'Fis', 'G', 'Gis', 'A', 'Ais', 'H'];
const _deFlats = ['C', 'Des', 'D', 'Es', 'E', 'F', 'Ges', 'G', 'As', 'A', 'B', 'H'];
const _solSharps = ['Do', 'Do♯', 'Re', 'Re♯', 'Mi', 'Fa', 'Fa♯', 'Sol', 'Sol♯', 'La', 'La♯', 'Si'];
const _solFlats = ['Do', 'Re♭', 'Re', 'Mi♭', 'Mi', 'Fa', 'Sol♭', 'Sol', 'La♭', 'La', 'Si♭', 'Si'];

String noteName(int midi, NoteNaming naming, {bool flats = false}) {
  final table = switch (naming) {
    NoteNaming.english => flats ? _flats : _sharps,
    NoteNaming.german => flats ? _deFlats : _deSharps,
    NoteNaming.solfege => flats ? _solFlats : _solSharps,
  };
  return table[midi % 12];
}

/// A tuning, strings ordered as they sit on the instrument (lowest side first).
class Tuning {
  const Tuning(this.id, this.name, this.strings, {this.flats = false});

  /// Stable key used for saving. Never rename.
  final String id;

  /// Proper names shown as they are; 'standard', 'halfDown' and 'wholeDown'
  /// are translated through [id] by the UI.
  final String name;
  final List<int> strings;
  final bool flats;
}

const Map<Instrument, List<Tuning>> tunings = {
  Instrument.guitar: [
    Tuning('standard', 'Standard', [40, 45, 50, 55, 59, 64]),
    Tuning('dropD', 'Drop D', [38, 45, 50, 55, 59, 64]),
    Tuning('halfDown', 'Half step down', [39, 44, 49, 54, 58, 63], flats: true),
    Tuning('wholeDown', 'Whole step down', [38, 43, 48, 53, 57, 62]),
    Tuning('dropC', 'Drop C', [36, 43, 48, 53, 57, 62]),
    Tuning('dadgad', 'DADGAD', [38, 45, 50, 55, 57, 62]),
    Tuning('openG', 'Open G', [38, 43, 50, 55, 59, 62]),
    Tuning('openD', 'Open D', [38, 45, 50, 54, 57, 62]),
    Tuning('openE', 'Open E', [40, 47, 52, 56, 59, 64]),
    Tuning('seven', '7-string', [35, 40, 45, 50, 55, 59, 64]),
  ],
  Instrument.bass: [
    Tuning('standard', 'Standard', [28, 33, 38, 43]),
    Tuning('dropD', 'Drop D', [26, 33, 38, 43]),
    Tuning('halfDown', 'Half step down', [27, 32, 37, 42], flats: true),
    Tuning('wholeDown', 'Whole step down', [26, 31, 36, 41]),
    Tuning('five', '5-string', [23, 28, 33, 38, 43]),
    Tuning('six', '6-string', [23, 28, 33, 38, 43, 48]),
  ],
  Instrument.ukulele: [
    Tuning('standard', 'Standard', [67, 60, 64, 69]),
    Tuning('lowG', 'Low G', [55, 60, 64, 69]),
    Tuning('dTuning', 'D-Tuning', [69, 62, 66, 71]),
    Tuning('halfDown', 'Half step down', [66, 59, 63, 68], flats: true),
    Tuning('baritone', 'Baritone', [50, 55, 59, 64]),
  ],
};

Tuning tuningById(Instrument i, String? id) =>
    tunings[i]!.firstWhere((t) => t.id == id, orElse: () => tunings[i]!.first);

class StringMatch {
  const StringMatch(this.index, this.cents);
  final int index;

  /// Offset from the string's target, after octave folding.
  final double cents;
}

/// Finds which string [hz] belongs to, or null if it fits none.
///
/// With [locked] set, only that string is considered and octaves are folded,
/// so 12th-fret harmonics and weak fundamentals still land on it.
StringMatch? matchString(double hz, Tuning tuning, double a4, {int? locked}) {
  if (locked != null) {
    var c = centsBetween(hz, midiToHz(tuning.strings[locked], a4));
    // Only fold clear octaves: a string that is a fifth flat must read as flat.
    while (c > 1050) {
      c -= 1200;
    }
    while (c < -1050) {
      c += 1200;
    }
    return StringMatch(locked, c);
  }
  StringMatch? best, harmonic;
  for (var i = 0; i < tuning.strings.length; i++) {
    final c = centsBetween(hz, midiToHz(tuning.strings[i], a4));
    if (best == null || c.abs() < best.cents.abs()) best = StringMatch(i, c);
    final h = c - 1200;
    if (h.abs() < 40 && (harmonic == null || h.abs() < harmonic.cents.abs())) {
      harmonic = StringMatch(i, h);
    }
  }
  // An exact octave above one string beats being far away from another.
  if (harmonic != null && best!.cents.abs() > 90) return harmonic;
  return best!.cents.abs() <= 450 ? best : null;
}
