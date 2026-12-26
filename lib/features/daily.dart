import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../core/progress.dart';
import '../core/settings.dart';
import '../core/util.dart';
import '../core/music.dart' show Strings;
import 'exercise.dart';
import 'pitch.dart';
import 'pulse.dart';
import 'rhythm.dart';
import 'voice.dart';

typedef DailyResult = ({bool review, int ok, int tot, int minutes, List<(DailyBlock, List<int>)> rows});

/// Programma di oggi: resta lo stesso per tutto il giorno, finché non cambiano strumento, corde o canto.
class DailyPlan {
  static const _key = 'studioDaily_v1';
  static DailyResult? last;

  static List<DailyBlock> today() {
    final s = Store.map(_key), day = dayKey(), player = settings.player, voice = settings.dailyVoice, who = '${player.id ?? 'any'}${Strings.count(player.id)}';
    if (s['day'] == day && s['voice'] == voice && s['who'] == who && s['plan'] is List) {
      final saved = [for (final id in s['plan'] as List) blockOf('$id', player)];
      if (saved.length == 5 && !saved.contains(null)) return saved.cast();
    }
    final p = makePlan(day, voice, player, progress);
    Store.write(_key, {'day': day, 'voice': voice, 'who': who, 'plan': p});
    return [for (final id in p) blockOf(id, player)!];
  }

  static int minutes(List<DailyBlock> l) => jsRound(l.fold(0, (s, b) => s + b.n * b.sec) / 60);

  /// Un blocco per ogni area in cui si sbaglia di più.
  static List<DailyBlock> review() {
    final weak = progress.weak(), gens = settings.player.gens;
    return [
      for (final a in {for (final t in weak) t.area})
        if (a == 'mine')
          ...weak.where((t) => t.area == 'mine').map((t) => t.id.split('-').first).where(gens.contains).take(1).map((g) => blockOf('mine:$g', settings.player)!)
        else
          ...dailyBlocks.where((b) => b.area == a).take(1),
    ].take(4).toList();
  }
}

/// Un allenamento in corso: un blocco dopo l'altro, ognuno con il suo esercizio.
class DailySession extends ChangeNotifier {
  DailySession(this.blocks, {this.review = false}) : results = [for (final _ in blocks) [0, 0]] {
    final sound = settings.player.sound;
    if (sound != null && sound != settings.instrument) settings.setInstrument(sound);
    progress.weighted = true;
    _life = AppLifecycleListener(onPause: () => _timer?.cancel());
    _open();
  }
  final List<DailyBlock> blocks;
  final bool review;
  final List<List<int>> results;
  final _t0 = DateTime.now();
  int i = 0, done = 0;
  Timer? _timer;
  /// In secondo piano niente deve partire da solo, microfono compreso: al ritorno c'è «Prossimo blocco».
  late final AppLifecycleListener _life;
  Exercise? exercise;
  DailyResult? result;

  DailyBlock get block => blocks[i];
  bool get full => done >= block.n;
  double get fraction => (blocks.take(i).fold(0, (s, b) => s + b.n) + done) / blocks.fold(0, (s, b) => s + b.n);

  static Exercise _create(DailyBlock b, void Function(bool) onAnswer) {
    final level = levelFor(b, settings.player, progress);
    return switch (b.id) {
      'identify' || 'find' => IntervalsExercise(level: level, onAnswer: onAnswer, sub: b.id),
      'chords' => ChordsExercise(level: level, onAnswer: onAnswer),
      'notes' => NotesExercise(level: level, onAnswer: onAnswer),
      'melody' => MelodyExercise(level: level, onAnswer: onAnswer),
      'cadence' => CadenceExercise(level: level, onAnswer: onAnswer),
      'rhythm' => RhythmExercise(level: level, onAnswer: onAnswer, sub: RhythmSub.quiz),
      'dictation' => RhythmExercise(level: level, onAnswer: onAnswer, sub: RhythmSub.dictation),
      'tap' => RhythmExercise(level: level, onAnswer: onAnswer, sub: RhythmSub.tap),
      'pulse' => PulseExercise(level: level, onAnswer: onAnswer, sub: PulseSub.quiz),
      'singint' => VoiceExercise(level: level, onAnswer: onAnswer, sub: VoiceSub.interval),
      'singmel' => VoiceExercise(level: level, onAnswer: onAnswer, sub: VoiceSub.phrase),
      _ => MineExercise(level: level, onAnswer: onAnswer, gen: b.gen),
    };
  }

  void _open() {
    done = 0;
    final e = exercise = _create(block, _answered);
    // il canto comincia da sé: senza microfono non si può rispondere
    if (e is VoiceExercise) {
      e.next(autoPlay: false);
      unawaited(e.toggleMic());
    } else {
      e.next();
    }
  }

  void _answered(bool ok) {
    if (full) return;
    done++;
    results[i][1]++;
    if (ok) results[i][0]++;
    _timer?.cancel();
    if (full) {
      exercise!.last = true;
      if (ok) _timer = Timer(const Duration(milliseconds: 1700), next); // se è sbagliata si lascia il tempo di guardare
    } else if (ok && const {'rhythm', 'pulse', 'cadence'}.contains(block.mode)) {
      _timer = Timer(const Duration(milliseconds: 3200), () => exercise!.next(byButton: true));
    }
    // l'esercizio sta ancora aggiornando i suoi messaggi
    scheduleMicrotask(notifyListeners);
  }

  void next() {
    _timer?.cancel();
    _close();
    if (++i < blocks.length) {
      _open();
    } else {
      i--;
      _finish();
    }
    notifyListeners();
  }

  void _close() {
    final old = exercise;
    exercise = null;
    if (old == null) return;
    old.pause();
    if (old is VoiceExercise) old.restoreOctave(); // prima che nasca l'esercizio dopo
    // la schermata lo sta ancora guardando: si butta dopo il prossimo fotogramma
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _finish() {
    progress.weighted = false;
    final ok = results.fold(0, (s, r) => s + r[0]), tot = results.fold(0, (s, r) => s + r[1]);
    result = DailyPlan.last = (review: review, ok: ok, tot: tot, minutes: max(1, jsRound(DateTime.now().difference(_t0).inSeconds / 60)), rows: [for (final (k, b) in blocks.indexed) (b, results[k])]);
    if (review || tot == 0) return;
    final day = dayKey(), old = progress.daily[day];
    if (old == null || old[1] == 0 || ok / tot >= old[0] / old[1]) progress.daily[day] = [ok, tot];
    progress.save();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life.dispose();
    progress.weighted = false;
    exercise?.pause();
    exercise?.dispose();
    super.dispose();
  }
}
