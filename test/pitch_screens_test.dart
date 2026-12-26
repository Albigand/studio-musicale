import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/core/music.dart';
import 'package:studio_musicale/core/settings.dart';
import 'package:studio_musicale/features/pitch.dart';
import 'package:studio_musicale/ui/instrument.dart';

import 'support/app.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('Note: errore, suggerimento, correzione e domanda successiva', (t) async {
    await openApp(t);
    await open(t, 'notes');
    final e = exerciseOf<NotesExercise>(t), right = e.target!, wrong = e.setup.playable.firstWhere((m) => m != right);
    e.press(wrong);
    await wait(t, 100);
    expect(stats.totalQuestions, 1);
    expect(stats.score, 0);
    e.press(right);
    await wait(t, 100);
    expect((stats.score, stats.totalQuestions, e.solved), (5, 1, true));
    await wait(t, 1500);
    expect(e.solved, false, reason: 'dopo 1450 ms arriva la domanda nuova');
    e.press(e.target!);
    expect(stats.score, 15);
    expect(progress.area('notes').tot, 2);
    await close(t);
  });

  testWidgets('Il tasto evidenziato è in vista su ogni strumento, a 320 e 390 px', (t) async {
    for (final width in [320.0, 390.0]) {
      await openApp(t, size: Size(width, 700));
      await open(t, 'notes');
      for (final inst in instruments.keys) {
        for (final strings in Strings.counts(inst).isEmpty ? [0] : Strings.counts(inst)) {
          if (strings > 0) Strings.set(inst, strings);
          for (final level in ['easy', 'hard']) {
            settings.update(() => settings.difficulty = level);
            settings.setInstrument(inst);
            await wait(t, 400);
            final e = exerciseOf<NotesExercise>(t);
            for (var i = 0; i < 4; i++) {
              final right = e.target!;
              e.press(e.setup.playable.firstWhere((m) => m != right));
              await wait(t, 400);
              expect(t.state<InstrumentViewState>(find.byType(InstrumentView)).isVisible(right), true, reason: '$inst $strings corde, $level, $width px, nota ${midiName(right)}');
              e.next();
              await wait(t, 350);
            }
          }
        }
      }
      expect(t.takeException(), null);
      await close(t);
    }
  });

  testWidgets('Fotografie delle schermate', (t) async {
    if (Platform.environment['FOTO'] == null) return;
    await openApp(t);
    Future<void> shot(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('${Platform.environment['FOTO']}/$name.png'));
    await shot('allena');
    for (final id in ['notes', 'intervals', 'chords', 'melody', 'cadence']) {
      await open(t, id);
      await shot(id);
      await close(t);
    }
    await open(t, 'notes');
    for (final inst in instruments.keys) {
      settings.setInstrument(inst);
      await wait(t, 400);
      final e = exerciseOf<NotesExercise>(t);
      e.press(e.setup.playable.firstWhere((m) => m != e.target));
      await wait(t, 400);
      await shot('inst_$inst');
    }
    await close(t);
  }, tags: 'foto');
}
