import 'dart:async';
import 'dart:developer' show Timeline;
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show FrameTiming;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studio_musicale/audio/dsp.dart';
import 'package:studio_musicale/audio/mic.dart';
import 'package:studio_musicale/audio/synth.dart';
import 'package:studio_musicale/core/music.dart';
import 'package:studio_musicale/core/settings.dart';
import 'package:studio_musicale/features/exercise.dart';
import 'package:studio_musicale/features/lesson.dart';
import 'package:studio_musicale/features/metro.dart';
import 'package:studio_musicale/features/pitch.dart';
import 'package:studio_musicale/features/pulse.dart';
import 'package:studio_musicale/features/rhythm.dart';
import 'package:studio_musicale/features/voice.dart';
import 'package:studio_musicale/main.dart';
import 'package:studio_musicale/ui/exercise_view.dart';
import 'package:studio_musicale/ui/lesson_page.dart';
import 'package:studio_musicale/ui/lessons_tab.dart';
import 'package:studio_musicale/ui/shell.dart';
import 'package:studio_musicale/ui/today_tab.dart';
import 'package:studio_musicale/ui/tuner_page.dart';

/// Cattura l'uscita del mixer (dopo il compressore), canale sinistro.
Future<List<double>> capture(Duration d, FutureOr<void> Function() body) async {
  final out = <double>[];
  final sub = SoLoud.instance.startMixerOutputStream().listen((b) {
    final f = Uint8List.fromList(b).buffer.asFloat32List();
    for (var i = 0; i < f.length; i += 2) {
      out.add(f[i]);
    }
  });
  await body();
  await Future<void>.delayed(d);
  SoLoud.instance.stopMixerOutputStream();
  await sub.cancel();
  return out;
}

/// Posizioni (in campioni) dove il suono riparte dopo il silenzio.
List<int> attacks(List<double> s, {double level = 0.01, int quiet = 2000}) {
  final r = <int>[];
  var silent = quiet;
  for (var i = 0; i < s.length; i++) {
    if (s[i].abs() > level) {
      if (silent >= quiet) r.add(i);
      silent = 0;
    } else {
      silent++;
    }
  }
  return r;
}

double energy(List<double> s, int from, int n) => sqrt([for (var i = from; i < min(from + n, s.length); i++) s[i] * s[i]].fold(0.0, (a, b) => a + b) / n);
void note(String s) => debugPrint('NOTTE $s');

/// Aspetta mentre l'app disegna.
Future<void> frames(WidgetTester t, int ms) async {
  final end = DateTime.now().add(Duration(milliseconds: ms));
  // almeno qualche fotogramma, anche se il computer è così carico da impiegarci secondi
  for (var i = 0; i < 12 || DateTime.now().isBefore(end); i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

Future<void> openSection(WidgetTester t, String id) async {
  t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => sectionOf(id).build()));
  await frames(t, 900);
}

Future<void> closeSection(WidgetTester t) async {
  t.state<NavigatorState>(find.byType(Navigator).first).pop();
  await frames(t, 900);
}

double peakOf(List<double> s) => s.fold(0.0, (m, x) => max(m, x.abs()));
Exercise exercise(WidgetTester t) => t.widget<ExerciseView>(find.byType(ExerciseView)).exercise;

/// --dart-define=SOLO=F8 esegue solo le prove che cominciano così.
const _only = String.fromEnvironment('SOLO');
void test(String name, WidgetTesterCallback body, {Timeout? timeout}) => testWidgets(name, body, timeout: timeout, skip: !name.startsWith(_only));

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await startUp();
  });

  test('B. accento e battito nello stesso rapporto del sito', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Text('audio'))));
    final s = await capture(const Duration(seconds: 3), () {
      final t0 = synth.now + 0.3;
      synth.drum('accent', t0, 1.1);
      synth.drum('click', t0 + 1, 1);
    });
    final a = attacks(s, level: 0.005);
    expect(a.length, 2);
    final d = 20 * log(energy(s, a[0], 2200) / energy(s, a[1], 2200)) / ln10;
    note('B: accento/battito ${d.toStringAsFixed(2)} dB (sito 5.90 su tutto il colpo), distanza ${a[1] - a[0]} campioni');
    expect(d, closeTo(5.9, 1));
    expect(a[1] - a[0], closeTo(44100, 44));
  });

  test('C. orologio dopo 10 s di silenzio', (t) async {
    await Future<void>.delayed(const Duration(seconds: 10));
    final wall = Stopwatch()..start();
    final a = synth.now;
    var worst = 0.0;
    for (var i = 0; i < 200; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      worst = max(worst, (synth.now - a - wall.elapsedMicroseconds / 1e6).abs());
    }
    note('C: scarto massimo dell\'orologio ${(worst * 1000).toStringAsFixed(1)} ms');
    expect(worst, lessThan(0.1));
  });

  test('note di tutti gli strumenti e tempo di preparazione', (t) async {
    for (final inst in instruments.values) {
      final w = Stopwatch()..start();
      final m = 12 * (inst.defaultOctave + 1);
      late int ready;
      final s = await capture(const Duration(milliseconds: 700), () async {
        await synth.chord(inst.id, [m, m + 4, m + 7]);
        ready = w.elapsedMilliseconds;
      });
      final peak = s.fold(0.0, (a, b) => max(a, b.abs()));
      note('${inst.id}: picco ${peak.toStringAsFixed(2)}, accordo pronto in $ready ms');
      expect(peak, inInclusiveRange(0.05, 1.2));
      synth.flush();
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    final silence = await capture(const Duration(milliseconds: 400), () {});
    expect(silence.fold(0.0, (a, b) => max(a, b.abs())), lessThan(0.01), reason: 'flush deve zittire tutto');
  });

  test('microfono vero: arrivano analisi', (t) async {
    final tracker = PitchTracker();
    var n = 0;
    await tracker.start(MicOptions.voice, (_, _) => n++);
    await Future<void>.delayed(const Duration(seconds: 3));
    await tracker.stop();
    note('microfono: $n analisi in 3 s');
    expect(n, greaterThan(20));
  });

  test('F4. partita completa dalle schermate vere', (t) async {
    await t.pumpWidget(const StudioApp());
    await t.pump(const Duration(seconds: 1));
    settings.update(() {
      settings.language = 'it';
      settings.notation = 'it';
      settings.difficulty = 'easy';
    });
    Future<void> frames(int ms) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await t.pump(const Duration(milliseconds: 16));
      }
    }

    final before = stats.totalQuestions;
    for (final id in ['notes', 'intervals', 'chords', 'melody', 'cadence']) {
      t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => sectionOf(id).build()));
      await frames(700);
      final sound = await capture(const Duration(milliseconds: 100), () => frames(900));
      final e = t.widget<ExerciseView>(find.byType(ExerciseView)).exercise;
      switch (e) {
        case NotesExercise():
          e.press(e.target!);
        case IntervalsExercise():
          e.press(e.target!.root + e.target!.type.semitones);
        case ChordsExercise():
          e.guess(e.target!.type);
        case MelodyExercise():
          e.notes.skip(1).toList().forEach(e.press);
        case CadenceExercise():
          e.guess(e.target!);
        default:
      }
      await frames(600);
      note('F4 $id: picco ${sound.fold(0.0, (m, x) => max(m, x.abs())).toStringAsFixed(2)}, ${stats.score} punti');
      debugPrint('FOTO $id');
      await frames(1200);
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await frames(500);
    }
    expect(stats.totalQuestions, before + 5);
    expect(stats.accuracy, '100%');
  });

  test('F5. ritmi, voce, poliritmie, accordatore', (t) async {
    await t.pumpWidget(const StudioApp());
    await frames(t, 800);
    await openSection(t, 'rhythm');
    final r = exercise(t) as RhythmExercise..setSub(RhythmSub.tap);
    await frames(t, 300);
    r.play();
    final times = [for (final x in r.expected) x.t];
    var i = 0;
    while (r.playing) {
      await t.pump(const Duration(milliseconds: 8));
      while (i < times.length && synth.heard >= times[i]) {
        r.tap(synth.heard - times[i++]);
      }
      if (i == 5) debugPrint('FOTO ritmo');
    }
    note('F5 prova a tempo: ${r.tapResult}');
    expect(r.tapResult, 'Precisione 100%');
    await closeSection(t);

    await openSection(t, 'pulse');
    final p = exercise(t) as PulseExercise..play();
    await frames(t, 1500);
    p.setLow(110);
    await frames(t, 700);
    final s = await capture(const Duration(milliseconds: 100), () => frames(t, 900));
    debugPrint('FOTO pulse');
    final hz = detectPitch(Float32List.fromList(s.sublist(8000, 12096)), MicOptions.tuner);
    note('F5 poliritmie: picco ${peakOf(s).toStringAsFixed(2)}, altezza ${hz.toStringAsFixed(1)} Hz (attesa 110)');
    expect(hz, closeTo(110, 1));
    // nessun buco: ogni 20 ms c'è suono
    var holes = 0;
    for (var k = 2000; k + 882 < s.length - 4410; k += 882) {
      if (peakOf(s.sublist(k, k + 882)) < 0.02) holes++;
    }
    note('F5 buchi nel suono continuo: $holes');
    expect(holes, 0);
    p.setSub(PulseSub.song);
    p.play();
    await frames(t, 1500);
    final song = await capture(const Duration(milliseconds: 100), () => frames(t, 900));
    note('F5 canzone: picco ${peakOf(song).toStringAsFixed(2)}');
    expect(peakOf(song), greaterThan(0.1));
    await closeSection(t);

    await openSection(t, 'vocal');
    final v = exercise(t) as VoiceExercise;
    await v.toggleMic();
    await frames(t, 4000);
    note('F5 voce: ${v.history.length} analisi');
    debugPrint('FOTO voce');
    expect(v.history.length, greaterThan(50));
    await closeSection(t);
    expect(v.mic.running, false);

    await openSection(t, 'tuner');
    final tuner = t.state<TunerPageState>(find.byType(TunerPage)).t;
    await tuner.toggleMic();
    await frames(t, 3000);
    note('F5 accordatore: ${tuner.history.length} analisi, «${tuner.status}»');
    debugPrint('FOTO accordatore');
    expect(tuner.history.length, greaterThan(15));
    final held = await capture(const Duration(milliseconds: 100), () async {
      tuner.playRef(45);
      await frames(t, 1200);
    });
    expect(peakOf(held), greaterThan(0.05));
    await closeSection(t);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('F5. metronomo: tocco vero, secondo piano, schermo spento', (t) async {
    await t.pumpWidget(const StudioApp());
    await frames(t, 800);
    await openSection(t, 'metro');
    binding.shouldPropagateDevicePointerEvents = true;
    final ages = <int>[];
    void watch(PointerEvent e) => e is PointerDownEvent ? ages.add(Timeline.now - e.timeStamp.inMicroseconds) : null;
    GestureBinding.instance.pointerRouter.addGlobalRoute(watch);
    final at = t.getCenter(find.text('TAP TAP')) * t.view.devicePixelRatio;
    for (var i = 0; i < 3; i++) {
      debugPrint('TASTO tocca ${at.dx.round()} ${at.dy.round()}');
      await frames(t, 1500);
    }
    GestureBinding.instance.pointerRouter.removeGlobalRoute(watch);
    binding.shouldPropagateDevicePointerEvents = false;
    note('F5 età dei tocchi veri in µs: $ages; ${metro.tapInfo}');
    expect(ages, isNotEmpty);
    expect(ages.every((a) => a > 0 && a < 1000000), true, reason: 'stessa base dei tempi');

    metro.setBpm(120);
    metro.start();
    await frames(t, 2000);
    debugPrint('FOTO metronomo');
    void regular(List<double> s, String when) {
      final a = attacks(s, level: 0.02, quiet: 4000), d = [for (var i = 1; i < a.length; i++) (a[i] - a[i - 1]) / 44100];
      note('F5 metronomo $when: ${a.length} colpi, distanze ${d.map((x) => x.toStringAsFixed(3)).toSet().take(6).join(' ')}');
      expect(a.length, greaterThan(8));
      expect(d.every((x) => (x - 0.5).abs() < 0.02), true);
    }

    regular(await capture(const Duration(milliseconds: 100), () => frames(t, 6000)), 'in primo piano');
    debugPrint('TASTO casa');
    await Future<void>.delayed(const Duration(seconds: 4));
    regular(await capture(const Duration(seconds: 8), () {}), 'in secondo piano');
    debugPrint('TASTO spegni');
    debugPrint('TASTO servizi');
    await Future<void>.delayed(const Duration(seconds: 15));
    regular(await capture(const Duration(seconds: 15), () {}), 'a schermo spento');
    debugPrint('TASTO torna');
    await Future<void>.delayed(const Duration(seconds: 4));
    expect(metro.playing, true);
    await frames(t, 500);
    metro.setBpm(60);
    await frames(t, 1000);
    metro.stop();
    final after = await capture(const Duration(milliseconds: 100), () => frames(t, 1500));
    expect(peakOf(after.sublist(8820)), lessThan(0.01), reason: 'fermato = silenzio');
    await closeSection(t);
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('F6. programma del giorno', (t) async {
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(const StudioApp());
    await frames(t, 1000);
    debugPrint('FOTO oggi');
    await frames(t, 700);
    await t.tap(find.byIcon(Icons.play_arrow).first);
    await frames(t, 1200);
    final s = t.state<DailyPageState>(find.byType(DailyPage)).session;
    for (final (i, b) in s.blocks.indexed) {
      final e = s.exercise!;
      final heard = await capture(const Duration(milliseconds: 100), () async {
        e.play();
        await frames(t, 1500);
      });
      note('F6 blocco ${b.id}: picco ${peakOf(heard).toStringAsFixed(2)}');
      if (i == 0) debugPrint('FOTO blocco');
      // «Che nota è qui?» e le note da cantare restano mute apposta
      if (e is! MineExercise && e is! VoiceExercise) expect(peakOf(heard), greaterThan(0.05), reason: b.id);
      s.next();
      await frames(t, 600);
    }
    expect(s.result, isNotNull);
    debugPrint('FOTO risultato');
    await frames(t, 700);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('F8. lezioni: audio, velocità, disegni', (t) async {
    await clearAllData(); // la velocità di un giro interrotto resta salvata
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(const StudioApp());
    shellTab.value = 2;
    await frames(t, 2500);
    debugPrint('FOTO lezioni');
    await frames(t, 800);
    await t.tap(find.byType(LessonCover).at(1));
    final build = <int>[];
    void timings(List<FrameTiming> l) => build.addAll(l.map((f) => f.buildDuration.inMicroseconds));
    binding.addTimingsCallback(timings);
    await frames(t, 1500);
    final p = t.state<LessonPageState>(find.byType(LessonPage)).player;
    expect(p.silent, false);
    final heard = await capture(const Duration(milliseconds: 100), () => frames(t, 4000));
    note('F8 lezione: picco ${peakOf(heard).toStringAsFixed(2)}, posizione ${p.time.value.toStringAsFixed(2)} s');
    expect(peakOf(heard), greaterThan(0.1));
    debugPrint('FOTO lezione');
    // la posizione avanza come l'orologio, alle tre velocità
    for (final speed in [1.25, 1.5, 0.75, 1.0]) {
      p.cycleSpeed();
      expect(lessons.speed, speed);
      await frames(t, 700);
      final a = p.time.value, w = Stopwatch()..start();
      await frames(t, 2500);
      final real = (p.time.value - a) / (w.elapsedMicroseconds / 1e6);
      note('F8 velocità $speed: misurata ${real.toStringAsFixed(3)}');
      expect(real, closeTo(speed, 0.06));
    }
    p.seek(p.duration - 9); // «7 → 10»: la freccia deve vedersi
    await frames(t, 2500);
    debugPrint('FOTO freccia');
    await frames(t, 700);
    p.seek(p.duration - 1);
    await frames(t, 2500);
    expect(p.playing, false);
    binding.removeTimingsCallback(timings);
    build.sort();
    note('F8 tempo di disegno per fotogramma: mediana ${build[build.length ~/ 2] ~/ 1000} ms, 95% ${build[build.length * 95 ~/ 100] ~/ 1000} ms su ${build.length}');
    await closeSection(t);
    // tutte le lezioni in tutte le lingue si aprono
    var opened = 0;
    for (final l in lessons.list) {
      for (final code in ['it', if (opened % 6 == 0) ...['en', 'fr', 'de', 'es', 'pt']]) {
        final track = await synth.out.track('audio/$code/${l.id}.mp3');
        track.dispose();
        opened++;
      }
    }
    note('F8 registrazioni aperte: $opened');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
