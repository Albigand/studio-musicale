import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:studio_musicale/audio/dsp.dart';
import 'package:studio_musicale/audio/mic.dart';
import 'package:studio_musicale/audio/synth.dart';
import 'package:studio_musicale/core/music.dart';
import 'package:studio_musicale/core/settings.dart';
import 'package:studio_musicale/features/pitch.dart';
import 'package:studio_musicale/main.dart';
import 'package:studio_musicale/ui/exercise_view.dart';
import 'package:studio_musicale/ui/shell.dart';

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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await startUp();
  });

  testWidgets('B. accento e battito nello stesso rapporto del sito', (t) async {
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

  testWidgets('C. orologio dopo 10 s di silenzio', (t) async {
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

  testWidgets('note di tutti gli strumenti e tempo di preparazione', (t) async {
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

  testWidgets('microfono vero: arrivano analisi', (t) async {
    final tracker = PitchTracker();
    var n = 0;
    await tracker.start(MicOptions.voice, (_, _) => n++);
    await Future<void>.delayed(const Duration(seconds: 3));
    await tracker.stop();
    note('microfono: $n analisi in 3 s');
    expect(n, greaterThan(20));
  });

  testWidgets('F4. partita completa dalle schermate vere', (t) async {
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
}
