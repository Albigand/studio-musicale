import 'dart:math';

import 'package:flutter/foundation.dart';

import '../audio/clock.dart';
import '../audio/synth.dart';
import '../core/music.dart';
import '../core/rhythm.dart';
import '../core/settings.dart';
import '../core/util.dart';
import '../ui/widgets.dart' show Mark;
import 'exercise.dart';

enum RhythmSub { explore, quiz, dictation, tap }

typedef TapTarget = ({double t, List<double?> err});

/// Ritmi: esplora, riconosci, ricostruisci, suona a tempo.
class RhythmExercise extends Exercise {
  RhythmExercise({super.level, super.onAnswer, this.sub = RhythmSub.explore}) {
    load(rhythmById('son'));
  }
  @override
  String get mode => 'rhythm';
  static const playCycles = 3;

  RhythmSub sub;
  late RhythmDef rhythm;
  late Meter meter;
  List<bool> a = [], b = [];

  /// Tempo scelto: 'mix' (tutti) oppure '7/8'…
  String pick = 'mix';
  int bpm = 90;
  bool click = true, playMine = false, answered = false, attempted = false, revealed = true;
  ({RhythmDef rhythm, List<bool> a})? target;
  List<RhythmDef> options = [];
  Map<String, Mark> choices = {};

  /// Esito passo per passo di «Ricostruisci»: giusto, sbagliato, mancante.
  List<Mark?>? marks;

  late final clock = StepClock(stepDur: () => 60 / bpm / meter.beat, onStep: _step, onTick: _tick, onStall: () {
    if (sub != RhythmSub.tap) return false;
    tapResult = 'Premi «Inizia la Prova»';
    say(Tone.neutral, 'Prova interrotta: il telefono è rimasto bloccato per un attimo e il conteggio non sarebbe stato giusto. Riprova.');
    stop();
    return true;
  });
  bool get playing => clock.running;

  /// Ritmo e taratura non suonano mai insieme: i tocchi misurerebbero il ritmo sbagliato.
  late final calibration = Calibration(before: stop);
  int get steps => meter.steps;
  static int hits(List<bool> bits) => bits.where((v) => v).length;

  void load(RhythmDef r) {
    rhythm = r;
    meter = Meter.of(r);
    a = toBits(r.a);
    b = (r.b ?? '').isNotEmpty ? toBits(r.b!) : List.filled(steps, false);
  }

  /// Finché non si risponde, metronomo e disegno non devono suggerire come è raggruppata la battuta.
  bool get neutral => hasGroupings(meter.num, meter.den) && !answered && (sub == RhythmSub.quiz || sub == RhythmSub.dictation);
  bool isPulse(int i) => neutral ? i % meter.div == 0 : meter.pulses.contains(i);
  bool isStrong(int i) => i == 0 || (!neutral && meter.strong.contains(i));

  // ------------------------------------------------------------- suono

  @override
  void play() => playing ? stop() : start();
  void start() {
    calibration.cancel();
    synth.flush();
    clock.start();
    if (sub == RhythmSub.tap) _beginRound();
    _refreshPlay();
  }

  void stop() {
    if (!playing) return;
    clock.stop();
    synth.flush();
    _refreshPlay();
  }

  void _refreshPlay() {
    busy = playing;
    playLabel = playing ? 'Ferma' : sub == RhythmSub.tap ? 'Inizia la Prova' : 'Ascolta Ritmo';
    refresh();
  }

  /// In «Esplora» la difficoltà non conta: il disegno resta.
  @override
  void reconfigure() => sub == RhythmSub.explore ? refresh() : next();

  @override
  void pause() {
    stop();
    calibration.cancel();
    super.pause();
  }

  @override
  void dispose() {
    clock.stop();
    calibration.dispose();
    super.dispose();
  }

  void _step(int k, double t) {
    final i = k % steps, cycle = k ~/ steps, line = sub == RhythmSub.dictation && target != null && !playMine ? target!.a : a;
    var pattern = true, metronome = click;
    if (sub == RhythmSub.tap) {
      if (cycle >= tapCycles) return;
      metronome = true;
      // Facile: il ritmo accompagna sempre. Medio: anche nel primo giro suonato. Difficile: subito a memoria
      pattern = cycle < roundListen + const {'easy': playCycles, 'medium': 1, 'hard': 0}[difficulty]!;
    }
    if (pattern && line[i]) synth.drum(rhythm.sound ?? 'clave', t, 0.9);
    if (pattern && b[i]) synth.drum(rhythm.soundB ?? 'snare', t, 0.8);
    if (metronome && isPulse(i)) {
      if (i == 0) {
        synth.drum('accent', t, 1.1);
      } else if (meter.den == 4 && meter.num > 4 && isStrong(i)) {
        synth.drum('accent', t, 0.5);
      } else {
        synth.drum('click', t, neutral ? 0.6 : 1);
      }
    }
  }

  void _tick() {
    if (sub == RhythmSub.tap && synth.heard > clock.timeOf(steps * tapCycles) + 0.12) _finishRound();
  }

  void setBpm(int v) {
    playing ? clock.retime(() => bpm = v) : bpm = v;
    refresh();
  }

  void _restarting(void Function() change) {
    final was = playing;
    stop();
    change();
    was ? start() : refresh();
  }

  // ------------------------------------------------------------- domande

  List<RhythmDef> _byLevel(List<RhythmDef> list) {
    final all = [for (final r in list) if (r.level != null) r], l = [for (final r in all) if (levels[difficulty]!.contains(r.level)) r];
    return l.length < 4 ? all : l; // pochi ritmi in questo tempo: si aggiungono quelli dei livelli dopo
  }

  List<RhythmDef> get library => [for (final r in RhythmStore.mine) if (pick == 'mix' || r.sig == pick) r, ...(pick == 'mix' ? rhythms : meterRhythms(pick))];

  @override
  void next({bool autoPlay = true, bool byButton = false}) {
    cancelAdvance();
    clock.stop();
    calibration.cancel();
    synth.flush();
    answered = attempted = playMine = tapDone = false;
    marks = null;
    choices = {};
    taps = [];
    expected = [];
    target = null;
    revealed = true;
    final pool = _byLevel(pick == 'mix' ? rhythms : meterRhythms(pick));
    RhythmDef other(List<RhythmDef> list) {
      final l = [for (final r in list) if (r.id != rhythm.id) r];
      return progress.pick(l.isEmpty ? list : l, 'rhythm', (r) => r.id);
    }

    switch (sub) {
      case RhythmSub.explore:
        final all = library;
        load(byButton ? other(all) : all.where((r) => r.id == rhythm.id).firstOrNull ?? (pick == 'mix' ? rhythmById('son') : meterRhythms(pick).first));
        if (rhythm.bpm != null) bpm = rhythm.bpm!;
        nextLabel = 'Altro Ritmo';
        say(Tone.neutral, 'La battuta è un cerchio e ogni colpo è un punto. Ascolta, segui la lancetta e tocca i punti per creare le tue variazioni.');
      case RhythmSub.quiz:
        final r = other(pool);
        load(r);
        target = (rhythm: r, a: toBits(r.a));
        revealed = false;
        // Le alternative hanno lo stesso tempo della domanda: altrimenti basterebbe contare i punti del cerchio
        final rivals = [for (final x in _byLevel(meterRhythms(r.meter))) if (x.id != r.id) x];
        options = shuffled([r, ...shuffled(rivals).take((difficulty == 'hard' ? 6 : 4) - 1)]);
        nextLabel = 'Nuovo Ritmo';
        say(Tone.neutral, 'Ascolta il ritmo nascosto: segui la lancetta, immagina la forma e scegli il nome giusto.');
      case RhythmSub.dictation:
        final level = difficulty;
        final sig = pick == 'mix' ? pickOne(const {'easy': ['4/4'], 'medium': ['4/4', '4/4', '3/4', '6/8'], 'hard': ['4/4', '3/4', '6/8', '5/4', '7/8']}[level]!) : pick;
        final (num, den) = parseSig(sig);
        final div = level == 'hard' ? (den == 4 && num <= 4 ? 4 : num <= 9 ? 2 : 1) : den == 4 && num <= 5 ? 2 : 1, n = num * div;
        final r = level == 'medium' && random() < 0.5 ? other(pool) : randomPattern(sig, div, max(2, jsRound(n * (level == 'medium' ? 0.5 : 0.35)) + randInt(level == 'hard' ? 3 : 2)));
        load(r);
        target = (rhythm: r, a: toBits(r.a));
        a = List.filled(steps, false);
        nextLabel = 'Nuovo Ritmo';
        say(Tone.neutral, 'Accendi i <strong>${hits(target!.a)} colpi</strong> che senti, sul cerchio o sulla griglia, poi premi <strong>Verifica</strong>.');
      case RhythmSub.tap:
        if (byButton || tapRhythm == null) tapRhythm = _nextTap();
        _loadTap();
    }
    // La prova a tempo parte solo quando l'utente è pronto
    autoPlay && sub != RhythmSub.tap && (sub != RhythmSub.explore || byButton) ? start() : _refreshPlay();
  }

  void setSub(RhythmSub s) {
    sub = s;
    next();
  }

  void choose(RhythmDef r) => _restarting(() {
        load(r);
        if (r.bpm != null) bpm = r.bpm!;
      });

  void guess(RhythmDef r) {
    final t = target;
    if (t == null) return;
    if (answered) {
      stop();
      load(r); // dopo la risposta: confronto libero fra le forme
      say(Tone.neutral, 'Stai ascoltando <strong>${r.name}</strong>. La risposta era <strong>${t.rhythm.name}</strong>.');
      return start();
    }
    final ok = r.id == t.rhythm.id;
    answered = revealed = true;
    answer(('rhythm', t.rhythm.id, t.rhythm.name), ok, points: 15);
    choices = ok ? {r.id: Mark.correct} : {r.id: Mark.wrong, t.rhythm.id: Mark.hint};
    say(ok ? Tone.success : Tone.error, ok ? 'Esatto! È <strong>${t.rhythm.name}</strong>. Ora guarda la sua forma mentre la ascolti.' : 'Era <strong>${t.rhythm.name}</strong>. Guarda la forma, poi tocca le altre risposte per confrontarle.');
    nextLabel = 'Prossimo Ritmo';
    refresh();
  }

  bool get editable => sub == RhythmSub.explore || (sub == RhythmSub.dictation && !answered);
  void toggleStep(bool main, int i) {
    if (!editable) return;
    final bits = main ? a : b;
    bits[i] = !bits[i];
    marks = null;
    if (!playing && bits[i]) synth.drum(main ? rhythm.sound ?? 'clave' : rhythm.soundB ?? 'snare', null, 0.9);
    refresh();
  }

  void rotate(int k) {
    List<bool> rot(List<bool> x) => [for (var i = 0; i < x.length; i++) x[(i - k + x.length * 2) % x.length]];
    a = rot(a);
    b = rot(b);
    refresh();
  }

  void clear() {
    a = List.filled(steps, false);
    b = List.filled(steps, false);
    refresh();
  }

  /// Vero se il disegno è ancora quello del ritmo scelto.
  bool get original => hitsKey(toBits(rhythm.a)) == hitsKey(a) && hitsKey(toBits(rhythm.b ?? '')) == hitsKey(b);
  String get title => original ? rhythm.name : '${rhythm.name} (modificato)';

  void toggleMine() {
    playMine = !playMine;
    playing ? refresh() : start();
  }

  void verify() {
    final goal = target?.a;
    if (goal == null || answered) return;
    if (!a.contains(true)) {
      say(Tone.neutral, 'Accendi almeno un punto prima di verificare.');
      return refresh();
    }
    final ok = listEquals(goal, a);
    answer(('dictation', meter.sig, 'Battuta di ${meter.sig}'), ok, points: 20, firstTry: !attempted);
    if (ok) {
      answered = true;
      marks = [for (final v in goal) v ? Mark.correct : null];
      final name = target!.rhythm.id.isEmpty ? '' : ' Era <strong>${target!.rhythm.name}</strong>.';
      say(Tone.success, 'Perfetto, ritmo ricostruito!$name Distanze fra i colpi: ${gaps(goal).join('–')}.');
    } else if (!attempted) {
      attempted = true;
      var right = 0, extra = 0;
      for (var i = 0; i < steps; i++) {
        if (a[i]) goal[i] ? right++ : extra++;
      }
      marks = [for (var i = 0; i < steps; i++) a[i] ? (goal[i] ? Mark.correct : Mark.wrong) : null];
      say(Tone.error, 'Colpi giusti: $right su ${hits(goal)}${extra > 0 ? ', $extra di troppo (in rosso)' : ''}. Correggi e riprova!');
    } else {
      answered = true;
      marks = [for (var i = 0; i < steps; i++) goal[i] ? (a[i] ? Mark.correct : Mark.hint) : a[i] ? Mark.wrong : null];
      say(Tone.error, 'Non ancora: in giallo trovi i colpi che mancavano. Riascolta seguendo la lancetta.');
    }
    if (answered) nextLabel = 'Prossimo Ritmo';
    refresh();
  }

  // ------------------------------------------------------------- tempo della battuta

  bool customMeter = false; // scelto «Altro…» nel menu dei tempi
  void _setPick(String sig) {
    pick = sig;
    tapRhythm = null;
    _bag = [];
  }

  void selectMeter(String sig, {bool custom = false}) {
    customMeter = custom;
    _setPick(sig);
    if (sub != RhythmSub.explore) return next(autoPlay: false, byButton: true);
    _restarting(() {
      if (sig != 'mix' && rhythm.meter != sig) {
        final (n, d) = parseSig(sig);
        final list = meterRhythms(sig);
        load(list.where((r) => r.id == '$sig:${defaultGroups(n, d).join('+')}').firstOrNull ?? list.first);
      }
      marks = null;
      say(Tone.neutral, sig == 'mix' ? 'Tutti i ritmi, in tutti i tempi. Scegline uno dall\'elenco.' : 'Battuta di <strong>$sig</strong>: il cerchio ora ha $steps passi. Scegli un ritmo, cambia le divisioni o premi Svuota e costruisci il tuo.');
    });
  }

  List<int> get divisions => [for (final d in meter.den == 4 ? const [1, 2, 3, 4] : const [1, 2]) if (d * meter.num <= 32) d];
  String divisionName(int d) => '${d * meter.num} passi (${d == 1 ? 'solo i battiti' : '$d per ogni ${meter.den == 4 ? 'quarto' : meter.den == 8 ? 'ottavo' : 'sedicesimo'}'})';

  /// Cambia in quanti passi è diviso ogni battito, tenendo i colpi che cadono ancora su un passo.
  void setDiv(int div) => _restarting(() {
        final old = meter.div;
        List<bool> conv(List<bool> x) => [for (var i = 0; i < meter.num * div; i++) i * old % div == 0 && x[i * old ~/ div]];
        a = conv(a);
        b = conv(b);
        meter = Meter(meter.num, meter.den, div, meter.groups);
      });

  void setGroups(List<int> groups) => _restarting(() {
        // Se il disegno è proprio quello degli accenti, segue i nuovi accenti; altrimenti cambia solo il metronomo
        String shape(List<int> g) => hitsKey([for (var i = 0; i < meter.num; i++) starts(g).contains(i)]);
        final r = shape(meter.groups) == hitsKey(a) ? meterRhythms(meter.sig).where((x) => hitsKey(toBits(x.a)) == shape(groups)).firstOrNull : null;
        r != null ? load(r) : meter = Meter(meter.num, meter.den, meter.div, groups);
      });

  // ------------------------------------------------------------- salva e condividi

  String shareStatus = '';
  void showSaved(RhythmDef r) {
    if (pick != 'mix' && pick != r.sig) {
      customMeter = false;
      _setPick('mix');
    }
    choose(r);
  }

  /// Vero se il ritmo è stato salvato (il campo del nome si può svuotare).
  bool saveCurrent(String name) {
    if (!a.contains(true) && !b.contains(true)) {
      shareStatus = 'Accendi almeno un colpo prima di salvare.';
      refresh();
      return false;
    }
    final r = decodeRhythm(codeOf(name))!;
    RhythmStore.add(r);
    showSaved(r);
    shareStatus = '«${r.name}» salvato: lo trovi in «I tuoi ritmi».';
    refresh();
    return true;
  }

  String codeOf(String name) => encodeRhythm(name.trim().isEmpty ? title : name, meter, a, b, bpm, rhythm.sound, rhythm.soundB);
  bool openCode(String text) {
    final r = decodeRhythm(text);
    if (r == null) {
      shareStatus = 'Non trovo un codice valido: incolla il messaggio intero, da RITMO in poi.';
      refresh();
      return false;
    }
    showSaved(r);
    shareStatus = 'Ecco «${r.name}». Se ti piace, premi Salva.';
    refresh();
    return true;
  }

  // ------------------------------------------------------------- suona a tempo

  RhythmDef? tapRhythm;
  List<RhythmDef> _bag = [];
  int listen = 0, roundListen = 2; // 0 = automatico in base al livello
  int get listenCycles => listen > 0 ? listen : const {'easy': 2, 'medium': 2, 'hard': 1}[difficulty]!;
  int get tapCycles => roundListen + playCycles;
  List<TapTarget> expected = [];
  List<({double pos, bool ok})> taps = [];
  bool tapDone = false;
  String tapResult = '';

  List<RhythmDef> get tapList {
    if (pick == 'mix') return [for (final id in tapOrder) rhythmById(id)];
    int rank(RhythmDef r) => tapOrder.contains(r.id) ? tapOrder.indexOf(r.id) : 100;
    return stableSorted(meterRhythms(pick), (x, y) => rank(x) - rank(y));
  }

  List<String> get passed => RhythmStore.passed[difficulty]!;
  RhythmDef _nextTap() {
    final list = tapList;
    if (difficulty == 'easy') {
      if (tapRhythm != null) return list[(list.indexWhere((r) => r.id == tapRhythm!.id) + 1) % list.length];
      return list.where((r) => !passed.contains(r.id)).firstOrNull ?? list.first; // si riparte da dove si era arrivati
    }
    if (_bag.isEmpty) _bag = [for (final r in shuffled(list)) if (r.id != tapRhythm?.id) r];
    return _bag.isEmpty ? list.first : _bag.removeLast();
  }

  void pickTap(RhythmDef r) {
    stop();
    tapRhythm = r;
    taps = [];
    _loadTap();
    _refreshPlay();
  }

  void setListen(int n) {
    stop();
    listen = n;
    _loadTap();
    _refreshPlay();
  }

  void _loadTap() {
    final r = tapRhythm!;
    load(r.tap != null ? r.copyWith(a: r.tap, b: '', sound: r.soundB == 'hat' || r.id == 'waltz' ? 'clave' : r.soundB) : r.copyWith(b: ''));
    final how = const {'easy': 'il ritmo ti accompagna sempre', 'medium': 'il ritmo ti accompagna ancora per un giro, poi resta solo il metronomo', 'hard': 'poi resta solo il metronomo'}[difficulty];
    final n = listenCycles;
    say(Tone.neutral, '<strong>${r.name}</strong>: ascolta ${n == 1 ? 'un giro' : '$n giri'}, poi suonalo per $playCycles giri toccando lo schermo ($how).');
    tapResult = 'Premi «Inizia la Prova»';
    nextLabel = 'Altro Ritmo';
  }

  void _beginRound() {
    taps = [];
    tapDone = false;
    roundListen = listenCycles;
    expected = [
      for (var c = roundListen; c < tapCycles; c++)
        for (var i = 0; i < steps; i++)
          if (a[i]) (t: clock.timeOf(c * steps + i), err: [null]),
    ];
    tapResult = 'Ascolta…';
  }

  double get tapWindow => min(const {'easy': 0.13, 'medium': 0.1, 'hard': 0.07}[difficulty]!, clock.stepDur() * 0.75);

  /// [age]: secondi passati dal tocco vero.
  void tap(double age) {
    if (sub != RhythmSub.tap || !playing || tapDone) return;
    final t = synth.heard - age;
    if (t < clock.timeOf(roundListen * steps) - tapWindow) return; // giri di solo ascolto
    synth.drum('tap', null, 0.5);
    TapTarget? best;
    for (final e in expected) {
      final d = (t - e.t).abs();
      if (e.err[0] == null && d <= tapWindow && (best == null || d < (t - best.t).abs())) best = e;
    }
    tapResult = 'Fuori tempo';
    if (best != null) {
      best.err[0] = t - best.t;
      final ms = jsRound((t - best.t) * 1000);
      tapResult = ms.abs() <= 25 ? 'Perfetto! (${ms > 0 ? '+' : ''}$ms ms)' : ms < 0 ? 'In anticipo ($ms ms)' : 'In ritardo (+$ms ms)';
    }
    taps.add((pos: (t - clock.origin) / clock.stepDur() / steps % 1, ok: best != null));
    refresh();
  }

  void _finishRound() {
    tapDone = true;
    clock.stop();
    final hit = [for (final e in expected) if (e.err[0] != null) e.err[0]!], extra = taps.where((m) => !m.ok).length;
    if (taps.isEmpty) {
      tapResult = 'Nessun colpo registrato';
      say(Tone.neutral, 'Non hai suonato: premi <strong>Inizia la Prova</strong> e batti toccando il cerchio o il pulsante.');
      return _refreshPlay();
    }
    final pct = jsRound(100 * hit.length / (expected.length + extra)), avg = hit.isEmpty ? 0 : jsRound(1000 * hit.fold(0.0, (s, e) => s + e) / hit.length), ok = pct >= 75, r = tapRhythm!;
    answer(('tap', r.id, r.name), ok, points: 20);
    if (ok && !passed.contains(r.id)) {
      passed.add(r.id);
      RhythmStore.save();
    }
    if (ok) nextLabel = 'Prossimo Ritmo';
    final trend = hit.isEmpty ? '' : avg.abs() <= 15 ? ' Sei ben centrato sul tempo.' : avg < 0 ? ' In media anticipi di ${-avg} ms.' : ' In media ritardi di $avg ms.';
    tapResult = 'Precisione $pct%';
    say(ok ? Tone.success : Tone.error, '<strong>$pct%</strong> dei colpi a tempo.$trend${ok ? ' Ottimo!' : avg.abs() > 60 ? ' Se ti sembra di essere a tempo, prova la taratura qui sotto.' : ' Prova ad abbassare i BPM.'}');
    _refreshPlay();
  }
}

/// Taratura: otto battiti da un secondo; la mediana degli scarti è il ritardo fra suono e tocco.
class Calibration extends ChangeNotifier {
  Calibration({this.before});
  final void Function()? before;
  static const _step = 1.0, _clicks = 8;
  String status = '';
  final _errs = <double>[];
  late final StepClock _clock = StepClock(
      stepDur: () => _step,
      ahead: 0.15,
      onStep: (k, t) {
        if (k < _clicks) synth.drum('woodhi', t, 1);
      },
      onTick: () {
        if (synth.now > _clock.timeOf(_clicks - 0.2)) _finish();
      });
  bool get running => _clock.running;

  void start() {
    before?.call();
    synth.flush();
    _errs.clear();
    _clock.start(1);
    status = 'Batti insieme a ogni suono, con il pulsante…';
    notifyListeners();
  }

  void cancel() {
    if (!running) return;
    _clock.stop();
    synth.flush();
    status = 'Taratura annullata.';
    notifyListeners();
  }

  void tap(double age) {
    if (!running) return;
    final t = synth.heard + synth.extraDelay - age - _clock.origin, i = ((t - 0.2) / _step).round(); // da 0,3 s di anticipo a 0,7 s di ritardo
    if (i < 0 || i >= _clicks) return;
    _errs.add(t - i * _step);
    status = 'Bene, continua… ${_errs.length} di $_clicks';
    notifyListeners();
  }

  void _finish() {
    _clock.stop();
    final errs = _errs.skip(1).toList()..sort(); // il primo tocco di solito è impreciso
    if (errs.length < 4) {
      status = 'Troppi pochi tocchi: riprova battendo insieme a ogni suono.';
    } else {
      setDelay(errs[errs.length >> 1]);
      status = 'Fatto: compenso ${jsRound(synth.extraDelay * 1000)} ms di ritardo. Vale per la lancetta e per le prove a tempo.';
    }
    notifyListeners();
  }

  void setDelay(double s) {
    synth.setExtraDelay(s);
    notifyListeners();
  }

  @override
  void dispose() {
    _clock.stop();
    super.dispose();
  }
}
