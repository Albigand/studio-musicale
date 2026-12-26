import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../audio/dsp.dart' show MicOptions;
import '../audio/mic.dart';
import '../audio/synth.dart';
import '../core/music.dart';
import '../core/progress.dart';
import '../core/settings.dart';
import '../core/util.dart';
import 'exercise.dart';
import 'pitch.dart';

enum VoiceSub { single, interval, scale, phrase }

typedef SeqNote = ({int degree, int semis});

/// Un punto del grafico: nota cantata (null = silenzio), se è centrata, nota richiesta (null = nascosta).
typedef Sung = ({double? midi, bool ok, int? target});

String signed(num n) => '${n >= 0 ? '+' : ''}$n';
String micError(Object e) => e is MicDenied ? 'Serve il permesso di usare il microfono: puoi darlo dalle impostazioni del telefono.' : 'Il microfono non si apre: forse lo sta usando un\'altra app.';

/// Intonazione: nota singola, intervalli su bordone, scale e modi, melodie da ripetere.
class VoiceExercise extends PitchExercise {
  VoiceExercise({super.level, super.onAnswer, this.sub = VoiceSub.single}) {
    // flauto e xilofono suonano troppo in alto per essere cantati: qui serve un registro comodo
    if (settings.octave > 4) {
      _octaveBefore = settings.octave;
      settings.octave = 3;
    }
  }
  int? _octaveBefore;

  /// L'ottava scelta per lo strumento torna com'era.
  void restoreOctave() {
    if (_octaveBefore != null) settings.octave = _octaveBefore!;
    _octaveBefore = null;
  }

  @override
  String get mode => 'vocal';
  static const historyLength = 180;
  static final List<({String id, String name, String hint})> patterns = [for (final j in data['scalePatterns']) (id: j['id'], name: j['name'], hint: j['hint'])];

  VoiceSub sub;
  final mic = PitchTracker();
  late final drone = HeldTone(synth);

  int target = 60, root = 60, dir = 1, idx = 0, octaves = 1, speed = 80;
  bool done = false, hinted = false, helped = false, demo = false;
  bool anyOctave = false, droneOn = false, descending = false, playEach = true, guided = true;
  Interval? interval;
  Scale scale = scales.first, phraseScale = scales.first;
  String pattern = patterns.first.id;
  List<SeqNote> seq = [];
  String Function(int) name = midiName;

  /// Cambia a ogni analisi del microfono: la ascoltano solo grafico e indicatori.
  final live = ValueNotifier(0);
  final history = <Sung>[];
  double hold = 0;
  String detected = '—', detail = 'In attesa della voce...';
  bool centered = false;
  Object? micFailure;

  static const _letter = {'m2': 1, 'M2': 1, 'm3': 2, 'M3': 2, 'P4': 3, 'TT': 3, 'P5': 4, 'm6': 5, 'M6': 5, 'm7': 6, 'M7': 6, 'P8': 0};
  void _respell() {
    final p = pc(root);
    List<(int, int)> degrees(List<int> l, [List<int>? letters]) => [for (final (i, s) in l.indexed) (letters?[i] ?? i, s)];
    name = switch (sub) {
      VoiceSub.single => midiName,
      VoiceSub.phrase => makeSpeller(p, degrees(phraseScale.up)),
      VoiceSub.interval => makeSpeller(p, [(dir > 0 ? _letter[interval!.id]! : (7 - _letter[interval!.id]!) % 7, (dir * interval!.semitones + 12) % 12)]),
      VoiceSub.scale => makeSpeller(p, [...degrees(scale.up, scale.letters), ...degrees(scale.down ?? const [])]),
    };
  }

  double get tolerance => const {'easy': 0.35, 'medium': 0.25, 'hard': 0.16}[difficulty]!;
  double get holdNeeded => switch (sub) { VoiceSub.single => 1.2, VoiceSub.interval => 1, _ => const {'easy': 0.6, 'medium': 0.45, 'hard': 0.35}[difficulty]! };

  /// Nei livelli più alti l'intervallo va trovato a orecchio: la fascia verde compare solo alla fine.
  bool get targetVisible => (sub != VoiceSub.interval && sub != VoiceSub.phrase) || difficulty == 'easy' || done || hinted;

  // ------------------------------------------------------------- domande

  Topic get _phraseTopic => ('singmel', '${seq.length}', 'Melodie di ${seq.length} note');

  @override
  void ask() {}

  @override
  void next({bool autoPlay = true, bool byButton = false}) {
    cancelAdvance();
    _stopDemo();
    micFailure = null; // chi continua senza microfono deve rileggere la domanda
    final skipped = byButton && mic.running && !done;
    if (skipped && sub == VoiceSub.interval && interval != null) progress.log(('singint', interval!.id, interval!.name), false);
    if (skipped && sub == VoiceSub.phrase && seq.isNotEmpty) progress.log(_phraseTopic, false);
    done = hinted = false;
    _forgetVoice(); // «Centrata!» vale per la nota di prima
    root = setup.reference;
    switch (sub) {
      case VoiceSub.single:
        _respell();
        _setTarget(pickOne([for (final m in setup.playable) if (m != target) m]));
        _askSingle();
      case VoiceSub.interval:
        // L'ottava è esclusa quando non si distinguerebbe dal bordone stesso
        final noOctave = droneOn || anyOctave;
        interval = progress.pick([for (final t in setup.intervals) if (t.id != interval?.id && !(t.id == 'P8' && noOctave)) t], 'singint', (t) => t!.id);
        dir = descending && random() < 0.5 ? -1 : 1;
        if (drone.on && drone.midi != root) drone.stop();
        _respell();
        _setTarget(root + dir * interval!.semitones);
        _askInterval();
      case VoiceSub.phrase:
        _buildPhrase();
      case VoiceSub.scale:
        if (byButton) scale = scales[(scales.indexOf(scale) + 1) % scales.length];
        if (drone.on && drone.midi != root) _startDrone();
        _buildSeq();
    }
    if (autoPlay) {
      if (sub == VoiceSub.scale && mic.running) {
        _cue();
      } else if (!(sub == VoiceSub.interval && drone.on) && sub != VoiceSub.scale) {
        play();
      }
    }
    _labels();
    refresh();
  }

  @override
  void reconfigure() {
    drone.stop();
    super.reconfigure();
  }

  @override
  void relabel() {
    drone.retune();
    _respell();
    if (!done) _ask();
    refresh();
  }

  void _ask() => switch (sub) { VoiceSub.single => _askSingle(), VoiceSub.interval => _askInterval(), VoiceSub.phrase => _askPhrase(), VoiceSub.scale => _askScale() };
  void _askSingle() => say(Tone.neutral, 'Ascolta <strong>${name(target)}</strong> e cantala finché la tua linea non entra nella fascia verde.');
  void _askInterval() => say(Tone.neutral, 'Bordone di <strong>${name(root)}</strong>: canta ${interval!.il}<strong>${interval!.name}</strong> ${dir > 0 ? 'sopra ↑' : 'sotto ↓'}');
  void _askPhrase() => say(Tone.neutral, 'Ascolta le <strong>${seq.length} note</strong> e ricantale in ordine. La prima è <strong>${name(root + seq[0].semis)}</strong>.');
  void _askScale() => say(Tone.neutral, '<strong>${scale.name}</strong> di ${name(root).replaceFirst(RegExp(r'-?\d+$'), '')}. ${scale.info}');

  void _buildPhrase() {
    phraseScale = melodyScale(difficulty);
    final notes = scaleNotes(root, phraseScale), before = [for (final n in seq) n.semis].join(',');
    do {
      seq = [for (final m in makeMelody(notes, pc(root), difficulty)) (degree: notes.indexOf(m) + 1, semis: m - root)];
    } while ([for (final n in seq) n.semis].join(',') == before);
    idx = 0;
    helped = false;
    history.clear();
    _respell();
    _setTarget(root + seq[0].semis);
    _askPhrase();
  }

  void _buildSeq() {
    seq = buildScaleSequence(scale, pattern, octaves);
    idx = 0;
    done = false;
    history.clear();
    _respell();
    _setTarget(root + seq[0].semis);
    _askScale();
  }

  void _setTarget(int midi) {
    target = midi;
    hold = 0;
  }

  // ------------------------------------------------------------- suono

  /// Mentre l'app suona il microfono non ascolta, altrimenti prenderebbe la nota per cantata.
  void _deafen(double s) => mic.mute(s <= 0 ? 0 : s + synth.out.latency);
  void _sound(int midi, double dur) {
    unawaited(synth.note(instrument, midi, dur));
    _deafen(dur + 0.1);
  }

  void _startDrone() => unawaited(drone.start(root, level: 0.14));
  Timer? _droneEnd;
  void _stopDrone() {
    _droneEnd?.cancel();
    drone.stop();
  }

  /// Breve se si ascolta dall'altoparlante, continuo con le cuffie.
  void _playDrone() {
    _droneEnd?.cancel();
    _startDrone();
    if (droneOn) return _deafen(0);
    _droneEnd = Timer(const Duration(milliseconds: 2600), () {
      drone.stop();
      busy = false;
      _labels();
      refresh();
    });
    _deafen(2.9);
  }

  @override
  void play() {
    switch (sub) {
      case VoiceSub.single:
        _sound(target, 1.8);
        waves(1100);
      case VoiceSub.interval:
        if (drone.on) {
          _stopDrone();
          _deafen(0);
        } else {
          _playDrone();
        }
        busy = drone.on;
      case VoiceSub.phrase:
        synth.flush();
        unawaited(synth.chord(instrument, [for (final n in seq) root + n.semis], 0.55, 0.95));
        final s = seq.length * 0.55 + 0.45;
        _deafen(s);
        waves((s * 1000).round() - 300);
      case VoiceSub.scale:
        demo ? _stopDemo() : _startDemo();
    }
    _labels();
    refresh();
  }

  void _labels() {
    playLabel = switch (sub) {
      VoiceSub.single => 'Ascolta Nota',
      VoiceSub.interval => drone.on ? 'Ferma Bordone' : 'Ascolta Bordone',
      VoiceSub.phrase => 'Ascolta Melodia',
      VoiceSub.scale => demo ? 'Ferma' : 'Ascolta e Canta Insieme',
    };
    nextLabel = const {VoiceSub.single: 'Cambia Nota', VoiceSub.interval: 'Altro Intervallo', VoiceSub.scale: 'Prossima Scala', VoiceSub.phrase: 'Altra Melodia'}[sub]!;
  }

  // Ascolto guidato della sequenza: si può cantare sopra anche senza microfono
  Timer? _demoTimer;
  double _demoAt = 0;
  void _startDemo() {
    cancelAdvance();
    micFailure = null;
    if (done || idx >= seq.length - 1) {
      idx = 0;
      done = false;
    }
    if (droneOn && !drone.on) _startDrone();
    demo = busy = true;
    _demoAt = synth.now + 0.06;
    _demoNote();
  }

  void _demoNext() {
    if (!demo) return;
    if (idx >= seq.length - 1) {
      _stopDemo();
      idx = 0;
      _setTarget(root);
      if (!mic.running) say(Tone.neutral, 'Finita! Riascoltala cantando insieme, oppure attiva il microfono e cantala da solo.');
      return refresh();
    }
    idx++;
    _demoNote();
  }

  void _demoNote() {
    final dur = 60 / speed;
    _setTarget(root + seq[idx].semis);
    unawaited(synth.note(instrument, target, max(0.5, dur * 1.15)));
    _demoAt += dur;
    _demoTimer = Timer(Duration(milliseconds: max(0, ((_demoAt - synth.now) * 1000).round())), _demoNext);
    refresh();
  }

  void _stopDemo() {
    if (!demo) return;
    _demoTimer?.cancel();
    demo = busy = false;
    _deafen(0.7);
    if (!droneOn) drone.stop();
    _labels();
  }

  /// Nota da imitare prima di cantare (solo nelle scale; la prima si sente sempre).
  void _cue() {
    if (playEach || idx == 0) _sound(target, 0.6);
  }

  // ------------------------------------------------------------- microfono

  Future<void> toggleMic() async {
    if (mic.running || mic.starting) return stopMic();
    micFailure = null;
    final started = mic.start(MicOptions.voice, _frame, onLost: () {
      micFailure = StateError('perso');
      stopMic();
    });
    refresh();
    try {
      await started;
    } catch (e) {
      micFailure = e;
      return refresh();
    }
    if (disposed || !mic.running) return;
    switch (sub) {
      case VoiceSub.single || VoiceSub.phrase:
        play();
      case VoiceSub.interval:
        if (!drone.on) play();
      case VoiceSub.scale:
        _stopDemo();
        if (droneOn && !drone.on) _startDrone();
        _cue();
    }
    refresh();
  }

  void stopMic() {
    unawaited(mic.stop());
    history.clear();
    hold = 0;
    _forgetVoice();
    refresh();
  }

  void _forgetVoice() {
    detected = '—';
    detail = 'In attesa della voce...';
    centered = false;
  }

  void _frame(double hz, double dt) {
    final shown = targetVisible ? target : null;
    void push(double? m, bool ok) {
      history.add((midi: m, ok: ok, target: shown));
      if (history.length > historyLength) history.removeAt(0);
    }

    if (hz <= 0) {
      push(null, false);
      hold = max(0, hold - dt);
      live.value++;
      return;
    }
    final sung = 69 + 12 * log(hz / synth.a4) / ln2;
    var diff = sung - target;
    final far = (diff / 12).round();
    if (anyOctave) diff -= 12 * far;
    final ok = diff.abs() <= tolerance, cents = (diff * 100).round();
    push(target + diff, ok);
    centered = ok;
    detected = name(sung.round());
    detail = ok
        ? 'Centrata! (${signed(cents)} cent · ${hz.toStringAsFixed(1)} Hz)'
        : !anyOctave && far != 0 && (diff - 12 * far).abs() <= tolerance
            ? 'Giusta, ma ${far.abs() == 1 ? "un'ottava" : '${far.abs()} ottave'} ${far > 0 ? 'sopra' : 'sotto'}'
            : !targetVisible
                ? (sub == VoiceSub.phrase ? 'Non ancora: ricanta la melodia in mente' : 'Non ancora: cerca la distanza dal bordone')
                : '${diff > 0 ? 'Troppo alto ↓ abbassa' : 'Troppo basso ↑ alza'} (${signed(cents)} cent)';
    if (!demo && !done) {
      hold = ok ? hold + dt : max(0, hold - dt);
      if (hold >= holdNeeded) _hit();
    }
    live.value++;
  }

  void _hit() {
    if ((sub == VoiceSub.phrase || sub == VoiceSub.scale) && idx < seq.length - 1) {
      idx++;
      hinted = false;
      _setTarget(root + seq[idx].semis);
      if (sub == VoiceSub.scale) _cue();
      return refresh();
    }
    done = true;
    switch (sub) {
      case VoiceSub.phrase:
        answer(_phraseTopic, !helped, points: 25);
        say(Tone.success, '${helped ? 'Melodia completata con un aiuto' : 'Bravo, melodia giusta'}: <strong>${[for (final n in seq) name(root + n.semis)].join(' – ')}</strong>.');
        advanceIn(2600);
      case VoiceSub.scale:
        answer(('scales', scale.id, scale.name), true, points: 30);
        final after = scales[(scales.indexOf(scale) + 1) % scales.length];
        say(Tone.success, '<strong>${scale.name}</strong> completata, ${seq.length} note!${guided ? ' Fra poco: <strong>${after.name}</strong>.' : ''}');
        advanceIn(3000, () {
          if (guided) scale = after;
          _buildSeq();
          _cue();
          refresh();
        });
      case VoiceSub.single:
        answer(('sing', '${pc(target)}', noteNames['it']![pc(target)]), true, points: 15);
        say(Tone.success, 'Intonazione perfetta su <strong>${name(target)}</strong>! Prossima nota…');
        advanceIn(1300);
      case VoiceSub.interval:
        answer(('singint', interval!.id, interval!.name), !hinted, points: 20);
        final art = interval!.il;
        say(Tone.success, 'Esatto! ${art[0].toUpperCase()}${art.substring(1)}<strong>${interval!.name}</strong> ${dir > 0 ? 'sopra' : 'sotto'} ${name(root)} è <strong>${name(target)}</strong>.');
        advanceIn(1900);
    }
    refresh();
  }

  // ------------------------------------------------------------- comandi

  void setSub(VoiceSub s) {
    cancelAdvance();
    _stopDemo();
    _stopDrone();
    synth.flush();
    sub = s;
    busy = false;
    history.clear();
    next(autoPlay: mic.running);
  }

  void restart() {
    cancelAdvance();
    _stopDemo();
    _buildSeq();
    if (mic.running) _cue();
    _labels();
    refresh();
  }

  void setScale({Scale? scale, String? pattern, int? octaves}) {
    this.scale = scale ?? this.scale;
    this.pattern = pattern ?? this.pattern;
    this.octaves = octaves ?? this.octaves;
    restart();
  }

  void setSpeed(int v) {
    speed = v;
    refresh();
  }

  @override
  void reference() => _sound(root, 1.5);
  void playNote() => demo ? null : _sound(target, 1);
  void skipNote() {
    if (demo || done || idx >= seq.length - 1) return;
    idx++;
    _setTarget(root + seq[idx].semis);
    _sound(target, 0.6);
    refresh();
  }

  void hint() {
    hinted = helped = true;
    _sound(target, 1.4);
    refresh();
  }

  void setDrone(bool v) {
    droneOn = v;
    _droneEnd?.cancel();
    if (!v) {
      drone.stop();
      if (!demo) busy = false;
    } else {
      _startDrone();
      _deafen(0);
      if (sub == VoiceSub.interval) {
        busy = true;
        if (interval!.id == 'P8') return next(autoPlay: false);
      }
    }
    _labels();
    refresh();
  }

  void setDescending(bool v) {
    descending = v;
    next(autoPlay: false);
  }

  void setAnyOctave(bool v) {
    anyOctave = v;
    sub == VoiceSub.interval && interval!.id == 'P8' ? next(autoPlay: false) : refresh();
  }

  @override
  void pause() {
    _stopDemo();
    _stopDrone();
    if (mic.running || mic.starting) stopMic();
    busy = false;
    _labels();
    super.pause();
    refresh();
  }

  @override
  void dispose() {
    _demoTimer?.cancel();
    _stopDrone();
    restoreOctave();
    unawaited(mic.stop());
    live.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- testi

  String get title => const {VoiceSub.single: 'Intona la nota', VoiceSub.interval: 'Canta l\'intervallo sul bordone', VoiceSub.scale: 'Canta scale e modi', VoiceSub.phrase: 'Canta la melodia'}[sub]!;
  String get targetTitle => switch (sub) { VoiceSub.interval => '${interval!.symbol.split(' ')[0]} ${dir > 0 ? '↑' : '↓'}', VoiceSub.phrase => targetVisible || idx == 0 ? name(target) : '?', _ => name(target) };
  String get targetInfo {
    final hz = '${synth.freq(target).toStringAsFixed(1)} Hz';
    return switch (sub) {
      VoiceSub.interval => targetVisible ? '${interval!.name}: ${name(target)} · $hz' : interval!.name,
      VoiceSub.phrase => 'nota ${idx + 1} di ${seq.length}',
      VoiceSub.scale => 'grado ${seq[idx].degree} · $hz',
      VoiceSub.single => hz,
    };
  }
}
