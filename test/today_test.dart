import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/audio/mic.dart';
import 'package:studio_musicale/audio/synth.dart';
import 'package:studio_musicale/core/progress.dart';
import 'package:studio_musicale/core/settings.dart';
import 'package:studio_musicale/core/util.dart';
import 'package:studio_musicale/features/daily.dart';
import 'package:studio_musicale/features/exercise.dart';
import 'package:studio_musicale/features/pitch.dart';
import 'package:studio_musicale/features/pulse.dart';
import 'package:studio_musicale/features/rhythm.dart';
import 'package:studio_musicale/features/voice.dart';
import 'package:studio_musicale/ui/today_tab.dart';

import 'support/app.dart';
import 'support/mic.dart';

/// Risponde alla domanda che c'è adesso; [ok] = in modo giusto.
Future<void> solve(WidgetTester t, Exercise e, bool ok) async {
  switch (e) {
    case NotesExercise():
      e.press(ok ? e.target! : e.setup.playable.firstWhere((m) => m != e.target));
    case IntervalsExercise():
      final g = e.target!;
      e.find ? e.press(g.root + g.type.semitones + (ok ? 0 : 1)) : e.guess(ok ? g.type : e.setup.intervals.firstWhere((x) => x.id != g.type.id));
    case ChordsExercise():
      e.guess(ok ? e.target!.type : e.setup.chords.firstWhere((x) => x.id != e.target!.type.id));
    case MelodyExercise():
      final all = e.notes.skip(1).toList();
      for (final m in all) {
        e.press(ok ? m : e.setup.playable.firstWhere((x) => x != m));
      }
    case CadenceExercise():
      e.guess(ok ? e.target! : e.options.firstWhere((x) => x.seq != e.target!.seq));
    case MineExercise():
      e.guess(ok ? e.q!.answer : (e.q!.answer + 1) % e.q!.choices.length);
    case PulseExercise():
      e.guess(ok ? e.target! : e.options.firstWhere((x) => x.id != e.target!.id));
    case RhythmExercise(sub: RhythmSub.quiz):
      e.guess(ok ? e.target!.rhythm : e.options.firstWhere((x) => x.id != e.target!.rhythm.id));
    case RhythmExercise(sub: RhythmSub.dictation):
      final goal = e.target!.a;
      for (var i = 0; i < goal.length; i++) {
        if (goal[i] == ok) e.toggleStep(true, i);
      }
      e.verify();
    case RhythmExercise():
      e.play();
      final times = [for (final x in e.expected) x.t + (ok ? 0 : e.clock.stepDur() * 0.9)];
      var i = 0;
      while (e.playing) {
        await t.pump(const Duration(milliseconds: 10));
        while (i < times.length && synth.heard >= times[i]) {
          e.tap(synth.heard - times[i++]);
        }
      }
    case VoiceExercise():
      for (var k = 0; k < 3000 && !e.done; k++) {
        FakeMic.hz = synth.freq(e.target);
        await t.pump(const Duration(milliseconds: 20));
      }
      FakeMic.hz = 0;
    default:
      fail('$e');
  }
}

void main() {
  setUpAll(() async {
    await loadFonts();
    newMic = FakeMic.new;
  });

  Future<DailySession> run(WidgetTester t, String? player, {bool voice = false}) async {
    settings.setPlayer(player);
    settings.update(() => settings.dailyVoice = voice);
    PitchTracker.clock = () => synth.out.rawTime;
    await wait(t, 300);
    await t.scrollUntilVisible(find.text('Inizia'), 100);
    await t.tap(find.text('Inizia'));
    await wait(t, 600);
    final s = t.state<DailyPageState>(find.byType(DailyPage)).session;
    var answered = 0;
    for (var guard = 0; s.result == null && guard < 200; guard++) {
      final e = s.exercise!, block = s.i, n = s.done, ok = answered % 5 != 4 || e is VoiceExercise;
      await solve(t, e, ok);
      answered++;
      for (var w = 0; w < 200 && s.i == block && s.done == n; w++) {
        await wait(t, 50);
      }
      expect(s.i != block || s.done == n + 1 || s.result != null, true, reason: '${s.block.id}: risposta non contata');
      // giusta → avanti da sola; sbagliata → avanti col pulsante
      if (!ok) {
        await wait(t, 300);
        s.full ? s.next() : e.next(byButton: true);
        await wait(t, 300);
      } else {
        await wait(t, 4500);
      }
      expect(t.takeException(), null, reason: s.block.id);
    }
    return s;
  }

  for (final (player, voice) in [(null, false), ('guitar', false), ('drums', false), ('voice', true), ('sax', false)]) {
    testWidgets('Programma del giorno completo: ${player ?? 'nessuno strumento'}${voice ? ' con il canto' : ''}', (t) async {
      await openApp(t);
      final plan = [for (final b in DailyPlan.today()) b.id];
      expect([for (final b in DailyPlan.today()) b.id], plan, reason: 'il programma resta lo stesso per tutto il giorno');
      final s = await run(t, player, voice: voice), r = s.result!;
      expect(r.tot, s.blocks.fold(0, (n, b) => n + b.n));
      expect(progress.daily[dayKey()], [r.ok, r.tot]);
      expect(dailyStreak(progress), 1);
      expect(progress.weighted, false);
      expect(find.textContaining('Allenamento completato'), findsWidgets);
      await t.tap(find.text('Fatto'));
      await wait(t, 1000);
      expect(find.text('1 giorno di fila'), findsOneWidget);
      expect(FakeMic.open, 0);
    }, timeout: const Timeout(Duration(minutes: 5)));
  }

  testWidgets('Uscire a metà chiede conferma e non segna il giorno', (t) async {
    await openApp(t);
    settings.setPlayer(null);
    await wait(t, 300);
    await t.tap(find.text('Inizia'));
    await wait(t, 600);
    final s = t.state<DailyPageState>(find.byType(DailyPage)).session;
    await solve(t, s.exercise!, true);
    await wait(t, 100);
    await t.tap(find.byIcon(Icons.close).first);
    await wait(t, 400);
    await t.tap(find.text('Continua'));
    await wait(t, 400);
    expect(find.byType(DailyPage), findsOneWidget);
    await t.tap(find.byIcon(Icons.close).first);
    await wait(t, 400);
    await t.tap(find.text('Interrompi'));
    await wait(t, 1000);
    expect(find.byType(DailyPage), findsNothing);
    expect(progress.daily, isEmpty);
    expect(progress.weighted, false);
  });

  testWidgets('Progressi e strumento a 320 px con testo grande; fotografie', (t) async {
    final dir = Platform.environment['FOTO'];
    for (final photo in [false, if (dir != null) true]) {
      await t.pumpWidget(const SizedBox()); // riparte dalla prima scheda
      await openApp(t, size: photo ? const Size(390, 1300) : const Size(320, 640), scale: photo ? 1 : 1.3);
      for (var i = 0; i < 30; i++) {
        progress.log(('notes', '${i % 7}', 'Do'), i % 3 != 0);
        progress.log(('chords', 'maj', 'Maggiore'), i % 5 == 0);
        progress.log(('mine', 'leap-any', 'Che salto è?'), i.isEven);
      }
      progress.days[addDays(dayKey(), -3)] = [12, 20];
      progress.days[addDays(dayKey(), -5)] = [50, 60];
      progress.save();
      DailyPlan.last = null;
      await wait(t, 300);
      Future<void> shot(String n) async {
        expect(t.takeException(), null, reason: n);
        if (photo) await expectLater(find.byType(MaterialApp), matchesGoldenFile('$dir/$n.png'));
      }

      await shot('oggi');
      Future<void> page(String title, String n) async {
        await t.scrollUntilVisible(find.text(title), 120, scrollable: find.byType(Scrollable).first);
        await t.tap(find.text(title));
        await wait(t, 700);
        await shot(n);
        if (!photo) {
          for (var i = 0; i < 12; i++) {
            await t.drag(find.byType(ListView).last, const Offset(0, -300));
            await wait(t, 100);
            await shot(n);
          }
        }
        await close(t);
      }

      await page('Che strumento suoni?', 'strumento');
      await page('Progressi', 'progressi');
      for (final (icon, n) in [(Icons.hearing_outlined, 'allena'), (Icons.speed_outlined, 'strumenti')]) {
        await t.tap(find.byIcon(icon));
        await wait(t, 300);
        await shot(n);
      }
    }
  });

  testWidgets('Il salvataggio copiato si ripristina', (t) async {
    await openApp(t);
    progress.log(('notes', '0', 'Do'), true);
    stats.answer(true, 10, true);
    final code = exportCode(progress, stats);
    progress.restore(null);
    stats.restore(null);
    expect(importCode('Ecco: $code', progress, stats), true);
    expect((progress.area('notes').tot, stats.score), (1, 10));
    expect(importCode('niente', progress, stats), false);
  });
}
