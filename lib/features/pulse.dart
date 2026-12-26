import 'dart:async';
import 'dart:math';

import '../audio/dsp.dart' show sampleRate;
import '../audio/pulse.dart';
import '../audio/synth.dart';
import '../core/i18n.dart';
import '../core/music.dart';
import '../core/settings.dart';
import '../core/util.dart';
import '../ui/widgets.dart' show Mark;
import 'exercise.dart';

enum PulseSub { beat, poly, chord, song, quiz }

typedef PolyRatio = ({String id, List<int> r, String interval, int semitones, String level});
typedef PolyChord = ({String id, List<int> r, String name, List<int> semis, String info});

extension on PolyRatio {
  String get un => id == 'P8' ? "un'" : 'una ';
}

/// Dal ritmo alla nota: gli stessi colpi, accelerati, diventano intervalli e accordi.
class PulseExercise extends Exercise {
  PulseExercise({super.level, super.onAnswer, this.sub = PulseSub.beat});
  @override
  String get mode => 'pulse';
  static final List<PolyRatio> ratioList = [for (final j in data['polyRatios']) (id: j['id'], r: ints(j['r']), interval: j['interval'], semitones: j['semitones'], level: j['level'])];
  static final List<PolyChord> chordList = [for (final j in data['polyChords']) (id: j['id'], r: ints(j['r']), name: j['name'], semis: ints(j['semis']), info: j['info'])];

  PulseSub sub;
  PolyRatio ratio = ratioList[1];
  PolyChord chord = chordList[0];
  PolyRatio? target;
  List<PolyRatio> options = [];
  Map<String, Mark> choices = {};
  bool answered = false, playing = false, gliding = false, bpm = false; // bpm: unità mostrata
  double low = 2, songDiv = 1;
  List<bool> layers = [true, true, true, true];

  List<int> get ratios => switch (sub) { PulseSub.beat || PulseSub.song => const [1], PulseSub.chord => chord.r, PulseSub.quiz => target?.r ?? const [2, 3], PulseSub.poly => ratio.r };
  double get _maxLow => 1000 * ratios.first / ratios.last;
  double get _startLow => sub == PulseSub.beat ? 2 : 2.5;
  double get _topLow => (sub == PulseSub.beat ? 220 : 130.81) * synth.a4 / 440;
  bool get hidden => sub == PulseSub.quiz && !answered;

  // ------------------------------------------------------------- motore

  PulseVoice? _voice;
  int _turn = 0;
  double _t0 = 0;
  final _blocks = <PulseBlock>[];

  @override
  void play() => playing ? stop() : start();
  void start({double? glideTo, double glideFor = 7}) {
    stop();
    synth.flush();
    playing = true;
    final turn = ++_turn;
    _t0 = synth.now + 0.25; // il generatore ha bisogno di un attimo per riempire la scorta
    final state = PulseState(ratios: ratios, low: low, song: sub == PulseSub.song, div: songDiv, layers: layers, a4: synth.a4);
    if (glideTo != null) {
      gliding = true;
      state.apply(('glide', [low, glideTo, glideFor]));
    }
    synth.out.pulse(state, _t0, (b) {
      if (turn != _turn) return;
      _blocks.add(b);
      if (_blocks.length > 60) _blocks.removeAt(0);
      if (gliding && b.gliding) low = b.f1 * ratios.first;
      if (_blocks.length > 1 && gliding && !b.gliding && _blocks[_blocks.length - 2].gliding) gliding = false;
    }).then((v) {
      if (turn != _turn) return v.stop();
      _voice = v;
      _t0 = v.at;
      for (final c in _waiting) {
        v.send(c);
      }
      _waiting.clear();
    }, onError: (Object e) {
      if (turn != _turn) return;
      stop();
      say(Tone.error, 'L\'audio del telefono non risponde.');
      refresh();
    });
    _refreshPlay();
  }

  final _waiting = <PulseCommand>[];
  void _send(String name, List<num> v) {
    if (!playing) return;
    _voice == null ? _waiting.add((name, v)) : _voice!.send((name, v));
  }

  void stop() {
    if (!playing) return;
    _turn++;
    playing = gliding = false;
    _voice?.stop();
    _voice = null;
    _waiting.clear();
    _blocks.clear();
    _refreshPlay();
  }

  @override
  void pause() {
    stop();
    super.pause();
  }

  @override
  void dispose() {
    _turn++;
    _voice?.stop();
    super.dispose();
  }

  void glideTo(double to, [double seconds = 7]) {
    to = min(to, _maxLow);
    if (!playing) return start(glideTo: to, glideFor: seconds);
    gliding = true;
    _send('glide', [low, to, seconds]);
    refresh();
  }

  void setLow(double v) {
    gliding = false;
    low = v.clamp(1.0, _maxLow);
    _send('low', [low]);
    refresh();
  }

  void faster() {
    if (low > 60) setLow(_startLow);
    glideTo(_topLow, 8);
  }

  void slower() {
    if (low < 10) setLow(_topLow);
    glideTo(_startLow, 8);
  }

  void setDiv(double v) {
    songDiv = v;
    _send('div', [v]);
    refresh();
  }

  void toggleLayer(int i) {
    layers = [...layers]..[i] = !layers[i];
    _send('layers', [for (final l in layers) l ? 1 : 0]);
    refresh();
  }

  /// Cosa si sta sentendo adesso: velocità, fase del giro e secondi di canzone.
  ({double low, double phase, double song})? get heard {
    if (!playing || _blocks.isEmpty) return null;
    final t = synth.heard - _t0;
    if (t < 0) return null;
    final b = _blocks.lastWhere((b) => b.frame / sampleRate <= t, orElse: () => _blocks.first), dt = min(b.dur, max(0.0, t - b.frame / sampleRate));
    final f = b.f0 * pow(b.f1 / b.f0, dt / b.dur);
    return (low: f * ratios.first, phase: (b.phase + (b.f0 + f) / 2 * dt) % 1, song: b.song + dt);
  }

  // ------------------------------------------------------------- domande

  void _refreshPlay() {
    busy = playing;
    playLabel = playing ? 'Ferma' : const {PulseSub.beat: 'Avvia il Battito', PulseSub.poly: 'Avvia i Due Ritmi', PulseSub.chord: 'Avvia i Ritmi', PulseSub.song: 'Ascolta la Canzone', PulseSub.quiz: 'Ascolta i Ritmi'}[sub]!;
    refresh();
  }

  void setSub(PulseSub s) {
    stop();
    sub = s;
    next();
  }

  @override
  void next({bool autoPlay = true, bool byButton = false}) {
    cancelAdvance();
    stop();
    answered = false;
    choices = {};
    if (byButton && sub == PulseSub.poly) ratio = ratioList[(ratioList.indexOf(ratio) + 1) % ratioList.length];
    if (byButton && sub == PulseSub.chord) chord = chordList[(chordList.indexOf(chord) + 1) % chordList.length];
    if (sub == PulseSub.song) songDiv = 1;
    nextLabel = const {PulseSub.beat: 'Ricomincia', PulseSub.poly: 'Altro Rapporto', PulseSub.chord: 'Altro Accordo', PulseSub.song: 'Ricomincia', PulseSub.quiz: 'Nuova Sfida'}[sub]!;
    if (sub == PulseSub.quiz) {
      options = [for (final x in ratioList) if (levels[difficulty]!.contains(x.level)) x];
      target = progress.pick([for (final x in options) if (x.id != target?.id) x], 'pulse', (x) => x!.id);
      say(Tone.neutral, 'Riconosci il poliritmo: quale <strong>intervallo</strong> diventerà quando lo acceleriamo?');
    } else {
      say(
          Tone.neutral,
          const {
            PulseSub.beat: 'Quando un battito diventa una nota? Avvia la cassa, poi premi <strong>Accelera</strong> o trascina il cursore.',
            PulseSub.poly: 'Due tamburi, due velocità. Accelera e senti il <strong>poliritmo</strong> trasformarsi in un <strong>intervallo</strong>.',
            PulseSub.chord: 'Tre o quattro ritmi insieme. Accelera e diventano un <strong>accordo</strong>: i numeri sono le proporzioni fra le note.',
            PulseSub.song: 'Una canzone intera fatta con un solo suono di cassa. Poi prova a <strong>rallentare le note</strong>.',
          }[sub]!);
    }
    low = _startLow;
    autoPlay && (sub == PulseSub.quiz || byButton) ? start() : _refreshPlay();
  }

  void pick({PolyRatio? ratio, PolyChord? chord}) {
    this.ratio = ratio ?? this.ratio;
    this.chord = chord ?? this.chord;
    _send('ratios', ratios);
    setLow(low);
  }

  void guess(PolyRatio x) {
    final t = target;
    if (t == null || answered) return;
    final ok = x.id == t.id;
    answered = true;
    answer(('pulse', t.id, '${t.r[1]}:${t.r[0]} ${t.interval}'), ok, points: 15);
    choices = ok ? {x.id: Mark.correct} : {x.id: Mark.wrong, t.id: Mark.hint};
    say(ok ? Tone.success : Tone.error, '${ok ? 'Esatto! È' : 'No, era'} <strong>${t.r[1]}:${t.r[0]}</strong>, ${t.un}<strong>${t.interval}</strong>. Ascolta mentre accelera…');
    nextLabel = 'Prossima Sfida';
    glideTo(_topLow, 6);
  }

  void compareWithPiano() {
    stop();
    final semis = switch (sub) { PulseSub.chord => chord.semis, PulseSub.poly => [0, ratio.semitones], PulseSub.quiz => [0, target!.semitones], _ => const [0] };
    final root = low >= 100 ? noteOf(low).midi : 57;
    unawaited(synth.chord('piano', [for (final s in semis) root + s], 0.02, 2));
  }

  // ------------------------------------------------------------- testi

  static ({int midi, String name, int cents}) noteOf(double hz) {
    final m = 69 + 12 * log(hz / synth.a4) / ln2, n = m.round();
    return (midi: n, name: midiName(n), cents: ((m - n) * 100).round());
  }

  static String fmt(double v) => v < 10 ? decimal(v.toStringAsFixed(1)) : '${v.round()}';
  static String _bpm(double v) => thousands((v * 60).round());

  ({String big, String small, String text, String notes}) readout(double low) {
    final r = ratios, rates = [for (final x in r) low * x / r[0]], top = rates.last;
    final notes = !hidden && sub != PulseSub.song && low >= 27
        ? [for (final hz in rates) (() {
              final n = noteOf(hz);
              return '${n.name}${n.cents.abs() > 4 ? ' (${n.cents > 0 ? '+' : ''}${n.cents} cent)' : ''}';
            })()].join('  ·  ')
        : '';
    if (sub == PulseSub.song) {
      final bar = songBars[(heard?.song ?? 0) ~/ songBar % songBars.length];
      return (
        big: playing ? bar.name[notation == 'it' ? 0 : 1] : 'Canzone',
        small: songDiv < 1.05 ? 'altezza originale' : 'altezze divise per ${fmt(songDiv)}',
        text: songDiv < 3
            ? 'Cassa, basso, accordi e melodia sono lo stesso colpo di cassa, ripetuto a velocità diverse. Spegni e riaccendi i livelli per sentirli uno a uno.'
            : songDiv < 24
                ? 'Stai rallentando le note: diventano ruvide e cominci a sentire i singoli colpi.'
                : 'Ecco cosa c\'era dentro la canzone: le note sono tornate a essere ritmi!',
        notes: '',
      );
    }
    if (hidden) return (big: '? : ?', small: 'conta i colpi di ogni tamburo', text: 'Ascolta due tamburi regolari che partono insieme. Quanti colpi fa ognuno prima di ritrovarsi?', notes: '');
    final perSec = low < 20 ? 'colpi al secondo' : 'Hz (colpi al secondo)', shown = r.length == 2 ? rates.reversed : rates;
    return (
      big: sub == PulseSub.beat ? (bpm ? _bpm(low) : fmt(low)) : (r.length == 2 ? r.reversed : r).join(' : '),
      small: sub == PulseSub.beat
          ? (bpm ? 'BPM = ${fmt(low)} $perSec' : '$perSec = ${_bpm(low)} BPM')
          : shown.map(bpm ? _bpm : fmt).join(' · ') + (bpm ? ' BPM' : low < 20 ? ' colpi/s' : ' Hz'),
      text: top < 14
          ? (sub == PulseSub.beat ? 'RITMO: riesci a contare ogni colpo. Ora accelera…' : 'RITMO: i colpi si separano bene e si incontrano solo all\'inizio di ogni giro. Ora accelera…')
          : low < 28
              ? 'ZONA DI CONFINE: intorno ai 20 colpi al secondo non riesci più a contarli. Il cervello comincia a fonderli.'
              : switch (sub) {
                  PulseSub.beat => 'ALTEZZA: gli stessi colpi ora sono una nota. Se raddoppi la velocità, sale di un\'ottava esatta.',
                  PulseSub.chord => 'ALTEZZA: ${chord.info}',
                  _ => _intervalText(sub == PulseSub.quiz ? target! : ratio),
                },
      notes: notes,
    );
  }

  static String _intervalText(PolyRatio x) {
    final cents = jsRound(1200 * log(x.r[1] / x.r[0]) / ln2), diff = cents - x.semitones * 100;
    return 'ALTEZZA: il rapporto ${x.r[1]}:${x.r[0]} ora è ${x.un}${x.interval}. ${diff == 0 ? 'Il doppio della velocità è la stessa nota, più acuta.' : 'Questa è «pura» ($cents cent); sul pianoforte misura ${x.semitones * 100} cent, una differenza ${diff.abs() <= 5 ? 'quasi impercettibile' : 'che un orecchio allenato sente'}.'}';
  }
}
