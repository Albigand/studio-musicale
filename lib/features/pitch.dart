import 'dart:async';

import '../audio/synth.dart';
import '../core/music.dart';
import '../core/pitch.dart';
import '../core/players.dart';
import '../core/progress.dart';
import '../core/settings.dart';
import '../ui/widgets.dart' show Mark;
import 'exercise.dart';

/// Esercizi con lo strumento disegnato: Note, Intervalli, Accordi, Dettato.
abstract class PitchExercise extends Exercise {
  PitchExercise({super.level, super.onAnswer}) {
    settings.octave = _bounded(settings.octave);
    _prepare();
  }
  String get instrument => settings.instrument;
  int _bounded(int o) => o.clamp(setup.octaveBounds.min, setup.octaveBounds.max);
  PitchSetup get setup => PitchSetup(mode: mode, instrument: instrument, difficulty: difficulty, rootPc: settings.rootPc, octave: settings.octave);

  Map<int, Mark> marks = {};
  int? previous;
  bool solved = false, attempted = false;

  /// Lo strumento in basso serve per rispondere, non solo per guardare.
  bool get usesInstrument => true;
  bool get canArpeggiate => false;
  /// Fiati, arpa e xilofono: i tasti fuori estensione non si possono suonare.
  Set<int> get disabledKeys {
    final r = setup.range;
    if (r == null || const {'keys', 'fretted', 'bowed'}.contains(instruments[instrument]!.family)) return const {};
    return {for (final m in setup.notes) if (m < r.min || m > r.max) m};
  }

  void press(int midi) => unawaited(synth.note(instrument, midi, 1.4));
  void _prepare() => synth.prepare(instrument, setup.notes, 1.4);

  @override
  void reconfigure() {
    settings.octave = _bounded(settings.octave);
    _prepare();
    super.reconfigure();
  }

  void reference() => unawaited(synth.note(instrument, setup.reference, 1.8));
  void arpeggio() {}

  /// Fa sentire una nota senza considerarla una risposta.
  void hear(int midi) => unawaited(synth.note(instrument, midi, 1.4));

  @override
  void next({bool autoPlay = true, bool byButton = false}) {
    cancelAdvance();
    solved = attempted = false;
    marks = {};
    ask();
    if (autoPlay) play();
    refresh();
  }

  void ask();
  void highlight(Iterable<int> midis) => marks = {for (final m in midis) m: Mark.root};
}

class NotesExercise extends PitchExercise {
  NotesExercise({super.level, super.onAnswer});
  @override
  String get mode => 'notes';
  int? target;

  @override
  Set<int> get disabledKeys {
    if (difficulty != 'easy') return super.disabledKeys;
    final ok = setup.playable.toSet();
    return {...super.disabledKeys, for (final m in setup.notes) if (!ok.contains(m)) m};
  }

  @override
  void ask() {
    previous = target;
    target = setup.pickNote(progress, target);
    playLabel = 'Ascolta Nota';
    nextLabel = 'Nuova Nota';
    say(Tone.neutral, 'Ascolta attentamente la nota e clicca sull\'elemento corrispondente.');
  }

  @override
  void play() {
    unawaited(synth.note(instrument, target!, 1.8));
    playLabel = 'Riascolta Nota';
    waves(1100);
    refresh();
  }

  @override
  void press(int midi) {
    super.press(midi);
    if (solved) return;
    final t = target!;
    final topic = ('notes', '${pc(t)}', (data['noteNames']['it'] as List)[pc(t)] as String);
    if (midi == t) {
      solved = true;
      marks = {t: Mark.correct};
      answer(topic, true, points: 10, firstTry: !attempted);
      say(Tone.success, 'Corretto! Era proprio <strong>${midiName(t)}</strong>. Prossimo suono in arrivo...');
      nextLabel = 'Avanti Subito';
      advanceIn(1450);
    } else {
      if (!attempted) {
        attempted = true;
        answer(topic, false, points: 0);
      }
      marks = {...marks, midi: Mark.wrong, t: Mark.hint};
      say(Tone.error, 'Hai scelto <strong>${midiName(midi)}</strong>, ma la risposta corretta era <strong>${midiName(t)}</strong> (evidenziata in giallo).');
      nextLabel = 'Prossima Nota';
    }
    refresh();
  }
}

class IntervalsExercise extends PitchExercise {
  IntervalsExercise({super.level, super.onAnswer, String? sub}) : find = (sub ?? settings.intervalMode) == 'find';
  @override
  String get mode => 'intervals';
  bool find;
  ({int root, Interval type})? target;
  Map<String, Mark> choices = {};
  @override
  bool get usesInstrument => find;
  @override
  bool get canArpeggiate => !find;
  int get _top => target!.root + target!.type.semitones;
  Topic get _topic => ('intervals', target!.type.id, target!.type.name);

  void setMode(bool f) {
    if (find == f) return;
    find = f;
    settings.update(() => settings.intervalMode = f ? 'find' : 'identify');
    next();
  }

  @override
  void ask() {
    target = setup.pickInterval(progress, target);
    choices = {};
    _question();
    if (find) marks = {target!.root: Mark.root};
  }

  void _question() {
    final root = midiName(target!.root), t = target!.type;
    if (find) {
      playLabel = 'Ascolta Tonica ($root)';
      nextLabel = 'Nuovo Intervallo';
      say(Tone.neutral, 'Partendo da <strong>$root</strong> (evidenziata), clicca sullo strumento ${t.un}<strong>${t.name} (${t.symbol})</strong>!');
    } else {
      playLabel = 'Ascolta Bicordo';
      nextLabel = 'Nuovo Bicordo';
      say(Tone.neutral, 'Ascolta il bicordo a partire da <strong>$root</strong> (o premi <strong>Arpeggia</strong>) e identifica l\'intervallo!');
    }
  }

  @override
  void relabel() {
    if (!solved && !attempted) _question();
    super.relabel();
  }

  @override
  void play() => _play(0.02);
  @override
  void arpeggio() => _play(0.28);
  void _play(double stagger) {
    if (find) {
      unawaited(synth.note(instrument, target!.root, 1.7));
      playLabel = 'Riascolta Tonica (${midiName(target!.root)})';
    } else {
      unawaited(synth.chord(instrument, [target!.root, _top], stagger, 2));
      playLabel = 'Riascolta Bicordo';
    }
    waves(stagger > 0.1 ? 1300 : 1000);
    refresh();
  }

  @override
  void press(int midi) {
    super.press(midi);
    if (!find || solved) return;
    final t = target!, root = midiName(t.root);
    if (midi == _top) {
      solved = true;
      marks = {t.root: Mark.root, midi: Mark.correct};
      later(260, () {
        if (target == t) unawaited(synth.chord(instrument, [t.root, _top], 0.02, 1.8));
      });
      answer(_topic, true, points: 12, firstTry: !attempted);
      say(Tone.success, 'Perfetto! <strong>${midiName(midi)}</strong> è ${t.type.il}<strong>${t.type.name} (${t.type.symbol})</strong> di <strong>$root</strong>!');
      nextLabel = 'Avanti Subito';
      advanceIn(1750);
    } else {
      if (!attempted) {
        attempted = true;
        answer(_topic, false, points: 0);
      }
      marks = {...marks, if (midi != t.root) midi: Mark.wrong, _top: Mark.hint};
      say(Tone.error, 'Hai cliccato <strong>${midiName(midi)}</strong>, ma ${t.type.il}<strong>${t.type.name}</strong> di <strong>$root</strong> è <strong>${midiName(_top)}</strong> (evidenziata).');
      nextLabel = 'Prossimo Intervallo';
    }
    refresh();
  }

  void guess(Interval chosen) {
    final t = target!, preview = [t.root, t.root + chosen.semitones];
    unawaited(synth.chord(instrument, preview, 0.14, 1.7));
    highlight(preview);
    if (!solved) {
      final a = midiName(t.root), b = midiName(_top);
      if (chosen.id == t.type.id) {
        solved = true;
        choices = {t.type.id: Mark.correct};
        answer(_topic, true, points: 15, firstTry: !attempted);
        say(Tone.success, 'Esatto! Tra <strong>$a</strong> e <strong>$b</strong> c\'è ${t.type.un}<strong>${t.type.name} (${t.type.symbol})</strong>. Prossimo bicordo...');
        nextLabel = 'Avanti Subito';
        advanceIn(1850);
      } else {
        if (!attempted) {
          attempted = true;
          answer(_topic, false, points: 0);
        }
        choices = {...choices, chosen.id: Mark.wrong, t.type.id: Mark.hint};
        say(Tone.error, 'Hai scelto <strong>${chosen.name}</strong>, ma era ${t.type.un}<strong>${t.type.name} (${t.type.symbol})</strong> ($a → $b).');
        nextLabel = 'Prossimo Bicordo';
      }
    }
    refresh();
  }
}

class ChordsExercise extends PitchExercise {
  ChordsExercise({super.level, super.onAnswer});
  @override
  String get mode => 'chords';
  ({int root, Chord type})? target;
  Map<String, Mark> choices = {};
  @override
  bool get usesInstrument => false;
  @override
  bool get canArpeggiate => true;
  List<int> _notes(Chord c) => [for (final i in c.intervals) target!.root + i];

  @override
  void ask() {
    target = setup.pickChord(progress, target);
    choices = {};
    playLabel = 'Ascolta Accordo';
    nextLabel = 'Nuovo Accordo';
    _question();
  }

  void _question() => say(Tone.neutral, 'Ascolta l\'accordo costruito su <strong>${pcName(target!.root)}</strong> e scegli la sua qualità qui sotto.');
  @override
  void relabel() {
    if (!solved && !attempted) _question();
    super.relabel();
  }

  @override
  void play() => _play(0.03);
  @override
  void arpeggio() => _play(0.24);
  void _play(double stagger) {
    unawaited(synth.chord(instrument, _notes(target!.type), stagger, 2.1));
    playLabel = 'Riascolta Accordo';
    if (solved) highlight(_notes(target!.type));
    waves(stagger > 0.1 ? 1400 : 1100);
    refresh();
  }

  void guess(Chord chosen) {
    final t = target!, root = pcName(t.root), topic = ('chords', t.type.id, t.type.name);
    unawaited(synth.chord(instrument, _notes(chosen), 0.035, 1.7));
    highlight(_notes(chosen));
    if (!solved) {
      if (chosen.id == t.type.id) {
        solved = true;
        choices = {t.type.id: Mark.correct};
        answer(topic, true, points: 15, firstTry: !attempted);
        say(Tone.success, 'Esatto! Era <strong>$root ${t.type.name}</strong> (${_notes(t.type).map(pcName).join(' – ')}). Prossimo accordo...');
        nextLabel = 'Avanti Subito';
        advanceIn(1850);
      } else {
        if (!attempted) {
          attempted = true;
          answer(topic, false, points: 0);
        }
        choices = {...choices, chosen.id: Mark.wrong, t.type.id: Mark.hint};
        say(Tone.error, 'Hai scelto <strong>$root ${chosen.name}</strong>, ma era <strong>$root ${t.type.name}</strong>. Clicca per confrontarli o vai avanti.');
        nextLabel = 'Prossimo Accordo';
      }
    }
    refresh();
  }
}

/// Dettato melodico: si ricostruisce la melodia nota per nota, la prima è regalata.
class MelodyExercise extends PitchExercise {
  MelodyExercise({super.level, super.onAnswer});
  @override
  String get mode => 'melody';
  List<int> notes = [];
  List<int?> slots = [], wrong = [];
  List<bool> locked = [];
  late Scale scale;
  Topic get _topic => ('melody', '${notes.length}-${scale.id}', '${notes.length} note, ${scale.plain}');
  int get cursor => slots.indexOf(null);

  @override
  void ask() {
    scale = melodyScale(difficulty);
    notes = setup.pickMelody(scale, notes);
    slots = [for (final (i, m) in notes.indexed) i == 0 ? m : null];
    locked = [for (var i = 0; i < notes.length; i++) i == 0];
    wrong = List.filled(notes.length, null);
    playLabel = 'Ascolta Melodia';
    nextLabel = 'Nuova Melodia';
    _question();
  }

  void _question() => say(Tone.neutral, 'Ascolta le <strong>${notes.length} note</strong> (${scale.plain}) e suonale sullo strumento. La prima è <strong>${midiName(notes.first)}</strong>.');
  @override
  void relabel() {
    if (!solved && !attempted) _question();
    super.relabel();
  }

  @override
  void play() => _playList(notes);
  void playMine() => _playList([for (final m in slots) ?m]);
  void _playList(List<int> l) {
    synth.flush();
    unawaited(synth.chord(instrument, l, 0.55, 0.95));
    waves(l.length * 550 + 300);
    refresh();
  }

  @override
  void press(int midi) {
    super.press(midi);
    final i = cursor;
    if (solved || i < 0) return;
    slots[i] = midi;
    wrong = List.filled(notes.length, null);
    if (!slots.contains(null)) later(350, _check);
    refresh();
  }

  void undo() {
    if (solved) return;
    for (var i = slots.length - 1; i >= 0; i--) {
      if (slots[i] != null && !locked[i]) {
        slots[i] = null;
        break;
      }
    }
    wrong = List.filled(notes.length, null);
    refresh();
  }

  void _check() {
    if (solved || slots.contains(null)) return;
    final good = [for (final (i, m) in slots.indexed) m == notes[i]], ok = !good.contains(false);
    answer(_topic, ok, points: 20, firstTry: !attempted);
    attempted = true;
    if (ok) {
      solved = true;
      highlight(notes);
      nextLabel = 'Prossima Melodia';
      say(Tone.success, 'Perfetto, melodia ricostruita! Prossima in arrivo…');
      advanceIn(2400);
    } else {
      wrong = [for (final (i, m) in slots.indexed) good[i] ? null : m];
      locked = good;
      slots = [for (final (i, m) in slots.indexed) good[i] ? m : null];
      say(Tone.error, 'Giuste <strong>${good.where((g) => g).length - 1} su ${notes.length - 1}</strong>: restano in verde. Riascolta e completa quelle barrate.');
    }
    refresh();
  }

  bool get canSolve => attempted && !solved;
  void solve() {
    if (solved) return;
    if (!attempted) answer(_topic, false, points: 0);
    attempted = solved = true;
    slots = [...notes];
    wrong = List.filled(notes.length, null);
    nextLabel = 'Prossima Melodia';
    say(Tone.neutral, 'Era: <strong>${notes.map(midiName).join(' – ')}</strong>. Riascoltala guardando i nomi.');
    highlight(notes);
    play();
  }
}

/// Giri di quattro accordi da riconoscere.
class CadenceExercise extends Exercise {
  CadenceExercise({super.level, super.onAnswer});
  @override
  String get mode => 'cadence';
  static const chordTime = 1.15;
  CadenceType? target, shown;
  List<CadenceType> options = [];
  Map<String, Mark> choices = {};
  bool answered = false;
  int lit = -1;
  int _run = 0;

  @override
  void next({bool autoPlay = true, bool byButton = false}) {
    cancelAdvance();
    final p = pickCadence(progress, difficulty, target);
    target = p.target;
    options = p.options;
    answered = false;
    shown = null;
    choices = {};
    playLabel = 'Ascolta il Giro';
    nextLabel = 'Nuovo Giro';
    _question();
    if (autoPlay) play();
    refresh();
  }

  void _question() => say(Tone.neutral, 'Quattro accordi in <strong>${pcName(settings.rootPc)}</strong>. Segui il basso e il colore di ogni accordo: che giro è?');
  @override
  void relabel() {
    if (!answered) _question();
    super.relabel();
  }

  @override
  void play() => _play(target!);
  void bassOnly() => _play(target!, bass: true);
  void _play(CadenceType c, {bool bass = false}) {
    synth.flush();
    final run = ++_run;
    final v = cadenceVoicing(c, settings.rootPc);
    unawaited(synth.play(settings.instrument, [
      for (final (i, notes) in v.indexed)
        for (final m in bass ? [notes[0] + 12] : notes) Sound(i * chordTime, m.toDouble(), chordTime + 0.35),
    ]));
    for (var i = 0; i <= 4; i++) {
      later((i * chordTime * 1000).round() + 30, () {
        if (run != _run) return;
        lit = i == 4 ? -1 : i;
        refresh();
      });
    }
    waves((chordTime * 4000).round() + 200);
    refresh();
  }

  void guess(CadenceType c) {
    final t = target!;
    shown = c;
    if (answered) {
      say(Tone.neutral, 'Stai ascoltando <strong>${c.roman}</strong>${c == t ? '' : '. La risposta era <strong>${t.roman}</strong>'}.');
      _play(c);
      return;
    }
    final ok = c == t;
    answered = true;
    shown = t;
    answer(('cadence', t.seq, t.roman), ok, points: 20);
    choices = ok ? {t.seq: Mark.correct} : {c.seq: Mark.wrong, t.seq: Mark.hint};
    nextLabel = 'Prossimo Giro';
    say(ok ? Tone.success : Tone.error, '${ok ? 'Esatto!' : 'Era'} <strong>${t.roman}</strong>: ${cadenceChordNames(t, settings.rootPc).join(', ')}. ${t.info}${ok ? '' : ' Clicca le risposte per confrontarle.'}');
    if (!ok) _play(t);
    refresh();
  }
}

/// Il Mio Strumento: domande mirate per chi suona.
class MineExercise extends Exercise {
  MineExercise({super.level, super.onAnswer, String? gen}) : gen = gen ?? settings.player.gens.first;
  @override
  String get mode => 'mine';
  String gen;
  Question? q;
  bool done = false;
  Map<int, Mark> choices = {};

  void setGen(String g) {
    gen = g;
    next();
  }

  @override
  void next({bool autoPlay = true, bool byButton = false}) {
    cancelAdvance();
    if (!settings.player.gens.contains(gen)) gen = settings.player.gens.first;
    final old = q?.explain;
    for (var i = 0; i < 6; i++) {
      q = makeQuestion(gen, settings.player, settings.instrument, difficulty);
      if (q!.explain != old) break;
    }
    done = false;
    choices = {};
    playLabel = 'Ascolta';
    nextLabel = 'Nuova Domanda';
    say(Tone.neutral, q!.text);
    if (autoPlay && !q!.silent) play();
    refresh();
  }

  @override
  void relabel() => done ? super.relabel() : next(autoPlay: false);
  @override
  void play() {
    _sound(q!.play);
    waves(1600);
    refresh();
  }

  void _sound(List<Sound> s) {
    synth.flush();
    unawaited(synth.play(q!.sound, s));
  }

  void guess(int i) {
    final question = q!;
    if (done) {
      final s = question.choices[i].play;
      if (s != null) _sound(s);
      return;
    }
    final ok = i == question.answer;
    done = true;
    answer(('mine', settings.player.topicId(gen), data['generators'][gen]['title'] as String), ok, points: 15);
    choices = ok ? {i: Mark.correct} : {i: Mark.wrong, question.answer: Mark.hint};
    say(ok ? Tone.success : Tone.error, '${ok ? 'Esatto!' : 'Non proprio.'} ${question.explain}');
    nextLabel = 'Prossima Domanda';
    if (question.silent || !ok) play();
    if (ok) advanceIn(2300);
    refresh();
  }
}
