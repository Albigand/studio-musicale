import 'music.dart';
import 'progress.dart';
import 'util.dart';

/// Regole comuni a Note, Intervalli, Accordi, Melodia: quali note si vedono e quali si possono chiedere.
class PitchSetup {
  const PitchSetup({required this.mode, required this.instrument, required this.difficulty, required this.rootPc, required this.octave});
  final String mode, instrument, difficulty;
  final int rootPc, octave;

  bool get _wide => difficulty == 'hard' || mode == 'chords' || mode == 'intervals';
  ({int min, int max}) get octaveBounds {
    final oct = instruments[instrument]!.oct;
    if (oct != null && mode != 'vocal') return (min: oct[0], max: instrument == 'violin' && mode == 'intervals' ? 4 : oct[1]);
    return (min: 2, max: _wide ? 5 : 6);
  }

  int get reference => (octave + 1) * 12 + rootPc;
  int get span => mode != 'melody' && _wide ? 24 : 12;
  ({int min, int max})? get range => mode == 'vocal' ? null : rangeOf(instrument);
  List<int> get notes => [for (var m = reference; m <= reference + span; m++) m];
  List<int> get playable => difficulty == 'easy' && mode != 'chords' ? [for (final m in notes) if (majorOffsets.contains((m - rootPc) % 12)) m] : notes;
  List<Interval> get intervals => [for (final t in intervalTypes) if (levels[difficulty]!.contains(t.level)) t];
  List<Chord> get chords => [for (final t in chordTypes) if (levels[difficulty]!.contains(t.level)) t];
  List<int> get _roots => difficulty == 'easy' ? majorOffsets : const [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];

  int pickNote(Progress progress, int? previous) {
    final r = range, inside = r == null ? const <int>[] : [for (final m in playable) if (m >= r.min && m <= r.max) m];
    final pool = inside.isNotEmpty ? inside : playable;
    int m;
    do {
      m = progress.pick(pool, 'notes', pc);
    } while (pool.length > 1 && m == previous);
    return m;
  }

  ({int root, Interval type}) pickInterval(Progress progress, ({int root, Interval type})? previous) {
    final r = range, types = intervals;
    var attempts = 0;
    while (true) {
      final type = progress.pick(types, 'intervals', (t) => t.id), root = reference + pickOne<int>(_roots);
      attempts++;
      final outside = r != null && (root < r.min || root + type.semitones > r.max);
      final same = previous != null && type.id == previous.type.id && root == previous.root;
      if (attempts >= 400 || !(outside || same)) return (root: root, type: type);
    }
  }

  ({int root, Chord type}) pickChord(Progress progress, ({int root, Chord type})? previous) {
    final types = chords;
    while (true) {
      final type = progress.pick(types, 'chords', (t) => t.id), root = reference + pickOne<int>(_roots);
      if (types.length > 1 && previous != null && type.id == previous.type.id && root == previous.root) continue;
      return (root: root, type: type);
    }
  }

  List<int> pickMelody(Scale scale, List<int> previous) {
    final r = range;
    var pool = scaleNotes(reference, scale);
    if (r != null) {
      final inside = [for (final m in pool) if (m >= r.min && m <= r.max) m];
      if (inside.length >= 3) pool = inside;
    }
    List<int> out;
    do {
      out = makeMelody(pool, rootPc, difficulty);
    } while (out.join(',') == previous.join(','));
    return out;
  }

  static int cadenceChoices(String difficulty) => const {'easy': 3, 'medium': 4, 'hard': 5}[difficulty]!;
}

/// Prossimo giro di accordi e risposte fra cui scegliere.
({CadenceType target, List<CadenceType> options}) pickCadence(Progress progress, String difficulty, CadenceType? previous) {
  final pool = [for (final c in cadences) if (levels[difficulty]!.contains(c.level)) c];
  final target = progress.pick([for (final c in pool) if (c != previous) c], 'cadence', (c) => c.seq);
  final others = shuffled([for (final c in pool) if (c != target) c]).take(PitchSetup.cadenceChoices(difficulty));
  return (target: target, options: shuffled([target, ...others]));
}
