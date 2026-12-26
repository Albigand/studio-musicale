import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/audio/mic.dart';
import 'package:studio_musicale/audio/synth.dart';
import 'package:studio_musicale/core/progress.dart' show DailyBlock, blockOf;
import 'package:studio_musicale/core/rhythm.dart';
import 'package:studio_musicale/core/settings.dart';
import 'package:studio_musicale/features/daily.dart';
import 'package:studio_musicale/features/metro.dart';
import 'package:studio_musicale/features/pitch.dart';
import 'package:studio_musicale/features/rhythm.dart';
import 'package:studio_musicale/features/voice.dart';
import 'package:studio_musicale/main.dart' show clearAllData;
import 'package:studio_musicale/ui/shell.dart' show Shell;
import 'package:studio_musicale/ui/today_tab.dart';

import 'support/app.dart';
import 'support/mic.dart';
import 'support/solve.dart';

Future<void> startAndForget(WidgetTester t, List<DailyBlock> blocks) async {
  startDaily(t.element(find.byType(Shell)), blocks).ignore();
  await wait(t, 500);
}

/// Difetti trovati dalle revisioni: non devono tornare.
void main() {
  setUpAll(() async {
    await loadFonts();
    newMic = FakeMic.new;
  });
  void state(WidgetTester t, bool background) {
    const down = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
    const up = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];
    (background ? down : up).forEach(t.binding.handleAppLifecycleStateChanged);
  }

  testWidgets('Programma del giorno: in secondo piano nulla riparte da solo', (t) async {
    final out = await openApp(t);
    final s = DailySession([blockOf('rhythm', settings.player)!, blockOf('singint', settings.player)!]);
    await wait(t, 300);
    await solve(t, s.exercise!, true);
    state(t, true);
    await wait(t, 300);
    final heard = out.log.length;
    await wait(t, 6000);
    expect((out.log.length, FakeMic.open), (heard, 0));
    state(t, false);
    s.dispose();
  });

  testWidgets('Programma del giorno: doppio tocco su «Prossimo blocco» e domanda già cambiata', (t) async {
    await openApp(t);
    await startAndForget(t, [blockOf('rhythm', settings.player)!, blockOf('notes', settings.player)!, blockOf('chords', settings.player)!]);
    final s = t.state<DailyPageState>(find.byType(DailyPage)).session, e = s.exercise! as RhythmExercise;
    await wait(t, 700);
    // «Prossimo» premuto prima dei 3,2 s: la domanda nuova non deve cambiare da sola
    await solve(t, e, true);
    e.next(byButton: true);
    final asked = e.rhythm.id;
    await wait(t, 4000);
    expect(e.rhythm.id, asked);
    await t.tap(find.text('Salta blocco'));
    await t.tap(find.text('Salta blocco'));
    await wait(t, 700);
    expect(s.i, 1);
    // con la domanda «Interrompere?» aperta tutto sta fermo
    while (!s.full) {
      await solve(t, s.exercise!, true);
      if (!s.full) s.exercise!.next();
    }
    await t.tap(find.byIcon(Icons.close));
    await wait(t, 3000);
    expect((s.i, find.text('Interrompi').evaluate().length), (1, 1));
    await t.tap(find.text('Interrompi'));
    await wait(t, 500);
  });

  testWidgets('La notazione segue la lingua finché non la si sceglie', (t) async {
    await openApp(t);
    expect(settings.notation, 'it');
    settings.update(() => settings.language = 'de');
    expect(settings.notation, 'en');
    settings.update(() => settings.light = false);
    settings.update(() => settings.language = 'fr');
    expect(settings.notation, 'it');
    settings.update(() => settings.notation = 'en');
    settings.update(() => settings.language = 'it');
    expect(settings.notation, 'en');
    synth.setExtraDelay(0.2);
    await t.runAsync(clearAllData);
    expect((settings.notation, synth.extraDelay), ('it', 0));
  });

  testWidgets('Programma del giorno: «Suona a tempo» cambia ritmo dopo una prova giusta', (t) async {
    await openApp(t);
    final s = DailySession([blockOf('tap', settings.player)!]), e = s.exercise! as RhythmExercise, first = e.rhythm.id;
    await solve(t, e, true);
    await wait(t, 3600);
    expect(e.rhythm.id, isNot(first));
    s.dispose();
  });

  testWidgets('«Suona a tempo»: se il telefono si blocca la prova si annulla e lo dice', (t) async {
    final out = await openApp(t);
    await open(t, 'rhythm');
    final e = exerciseOf<RhythmExercise>(t)..setSub(RhythmSub.tap);
    e.play();
    await wait(t, 500);
    final real = out.clock!;
    out.clock = () => real() + 2; // due secondi persi in un colpo
    await wait(t, 100);
    expect((e.playing, e.message.startsWith('Prova interrotta')), (false, true));
    await close(t);
  });

  testWidgets('Voce: registro comodo, silenzio all\'ingresso, ottava ripristinata', (t) async {
    final out = await openApp(t);
    settings.setInstrument('flute');
    expect(settings.octave, 5);
    await open(t, 'vocal');
    final e = exerciseOf<VoiceExercise>(t);
    expect((settings.octave, e.root), (3, 48));
    expect(out.log, isEmpty);
    FakeMic.denied = true;
    await e.toggleMic();
    expect(e.micFailure, isNotNull);
    e.next(byButton: true);
    expect(e.micFailure, null);
    FakeMic.denied = false;
    await close(t);
    await wait(t, 500);
    expect(settings.octave, 5);
    settings.setInstrument('piano');
  });

  testWidgets('Il primo cambio di difficoltà cambia subito la domanda', (t) async {
    await openApp(t);
    await open(t, 'chords');
    final e = exerciseOf<ChordsExercise>(t), before = e.target;
    settings.update(() => settings.difficulty = 'hard');
    await wait(t, 100);
    expect(identical(e.target, before), false);
    settings.update(() => settings.difficulty = 'easy');
    await close(t);
  });

  testWidgets('Ritmo e taratura non suonano insieme', (t) async {
    await openApp(t);
    await open(t, 'rhythm');
    final e = exerciseOf<RhythmExercise>(t);
    e.play();
    e.calibration.start();
    expect((e.playing, e.calibration.running), (false, true));
    e.play();
    expect((e.playing, e.calibration.running), (true, false));
    e.stop();
    e.calibration.start();
    e.setSub(RhythmSub.quiz);
    expect(e.calibration.running, false);
    // in «Esplora» cambiare difficoltà non tocca il disegno
    e.setSub(RhythmSub.explore);
    e.toggleStep(true, 1);
    final drawn = [...e.a];
    settings.update(() => settings.difficulty = 'hard');
    await wait(t, 100);
    expect(e.a, drawn);
    settings.update(() => settings.difficulty = 'easy');
    // un ritmo aperto da un codice azzera la prova in un altro tempo
    e.selectMeter('7/8');
    e.setSub(RhythmSub.tap);
    e.setSub(RhythmSub.explore);
    e.showSaved(rhythms.firstWhere((r) => r.sig == '3/4'));
    e.setSub(RhythmSub.tap);
    expect(e.pick, 'mix');
    await wait(t, 100);
    expect(t.takeException(), null);
    await close(t);
  });

  testWidgets('Metronomo: cambiare a raffica non perde colpi; l\'audio preso da altri si dice', (t) async {
    final out = await openApp(t);
    await open(t, 'metro');
    metro.start();
    for (var i = 0; i < 300; i++) {
      await t.pump(const Duration(milliseconds: 16));
      metro.change(() => metro.accents = [2, 1, 1, i.isEven ? 1 : 2]);
    }
    final times = [for (final (i, p) in out.log.indexed) if (!out.stopped.contains(i + 1)) p.at]..sort();
    expect(times.length, greaterThan(7));
    for (var i = 1; i < times.length; i++) {
      expect(times[i] - times[i - 1], closeTo(0.6, 1e-3));
    }
    await t.binding.defaultBinaryMessenger.handlePlatformMessage('studio_musicale/app', const StandardMethodCodec().encodeMethodCall(const MethodCall('stop', 'audio')), (_) {});
    await wait(t, 100);
    expect(metro.playing, false);
    expect(find.textContaining('un\'altra app sta usando l\'audio'), findsOneWidget);
    metro.accents = [2, 1, 1, 1];
    await close(t);
  });

  testWidgets('Cancella i dati salvati', (t) async {
    await openApp(t);
    settings.setInstrument('guitar');
    stats.answer(true, 15, true);
    await t.runAsync(clearAllData);
    expect((settings.instrument, stats.score), ('piano', 0));
  });
}
