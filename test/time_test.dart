import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/audio/synth.dart';
import 'package:studio_musicale/core/settings.dart';
import 'package:studio_musicale/features/metro.dart';
import 'package:studio_musicale/features/rhythm.dart';

import 'support/app.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('Suona a Tempo: chi batte giusto passa, chi batte a caso no', (t) async {
    final out = await openApp(t);
    await open(t, 'rhythm');
    final e = exerciseOf<RhythmExercise>(t)..setSub(RhythmSub.tap);
    await wait(t, 100);
    for (final good in [true, false]) {
      e.play();
      final times = [for (final x in e.expected) x.t + (good ? 0.03 : e.clock.stepDur())];
      expect(times, isNotEmpty);
      var i = 0;
      while (e.playing) {
        await t.pump(const Duration(milliseconds: 10));
        while (i < times.length && synth.heard >= times[i]) {
          e.tap(synth.heard - times[i++]);
        }
      }
      if (good) {
        expect(e.tapResult, 'Precisione 100%');
        expect(e.passed, contains(e.tapRhythm!.id));
        expect(e.message, contains('ritardi di 30 ms'));
      } else {
        expect(e.tapResult, isNot('Precisione 100%'));
      }
      await wait(t, 100);
    }
    expect(progress.area('tap').tot, 2);
    expect(out.log, isNotEmpty);
    await close(t);
  });

  testWidgets('Ricostruisci: due tentativi, poi la soluzione', (t) async {
    await openApp(t);
    await open(t, 'rhythm');
    final e = exerciseOf<RhythmExercise>(t)..setSub(RhythmSub.dictation);
    await wait(t, 300);
    final goal = e.target!.a;
    for (var i = 0; i < goal.length; i++) {
      if (goal[i]) e.toggleStep(true, i);
    }
    e.verify();
    expect((e.answered, stats.score), (true, 20));
    e.next(byButton: true);
    e.toggleStep(true, e.target!.a.indexOf(false));
    e.verify();
    expect(e.answered, false);
    e.verify();
    expect((e.answered, stats.score), (true, 20));
    await close(t);
  });

  testWidgets('Metronomo: tempo esatto, cambi al volo, secondo piano e notifica', (t) async {
    final out = await openApp(t), calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('studio_musicale/metronome'), (c) async {
      calls.add(c.method);
      return null;
    });
    await open(t, 'metro');
    List<double> times() => [for (final (i, p) in out.log.indexed) if (!out.stopped.contains(i + 1)) p.at]..sort();
    void regular(double step, {double from = 0}) {
      final l = times().where((x) => x >= from).toList();
      expect(l.length, greaterThan(3));
      for (var i = 1; i < l.length; i++) {
        expect(l[i] - l[i - 1], closeTo(step, 1e-6));
      }
    }

    metro.start();
    await wait(t, 4000);
    regular(0.6);
    metro.setBpm(150);
    final changed = synth.now;
    await wait(t, 3000);
    regular(0.4, from: changed + 0.3);
    // a schermo spento si programma più avanti; tornando, un cambio vale subito
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(out.inForeground, true, reason: 'l\'audio resta acceso');
    await wait(t, 3000);
    expect(times().last, greaterThan(synth.now + 2));
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(times().last, lessThan(synth.now + 0.6));
    metro.setBpm(100);
    final back = synth.now;
    await wait(t, 3000);
    regular(0.6, from: back + 0.7);
    await close(t);
    expect(metro.playing, false, reason: 'uscendo dalla pagina si ferma');
    expect(calls, ['start', 'stop']);
  });

  testWidgets('Metronomo: tace a battute alterne e accelera fino al traguardo', (t) async {
    final out = await openApp(t);
    await open(t, 'metro');
    metro
      ..setBpm(240)
      ..setGap('2+2')
      ..change(() => metro.ramp = true)
      ..change(() => metro.rampTo = 244);
    metro.start();
    await wait(t, 9000);
    expect(metro.bpm, 244);
    expect(out.log.length, lessThan(9 * 4.1 * 0.62));
    metro.stop();
    metro
      ..setGap('off')
      ..change(() => metro.ramp = false)
      ..setBpm(100);
    await close(t);
  });

  testWidgets('Taratura: la mediana dei ritardi diventa la compensazione', (t) async {
    await openApp(t);
    final c = Calibration()..start();
    var i = 0;
    final t0 = synth.now + 1;
    while (c.running) {
      await t.pump(const Duration(milliseconds: 10));
      if (i < 8 && synth.now >= t0 + i + 0.18) {
        c.tap(0);
        i++;
      }
    }
    expect(synth.extraDelay, closeTo(0.18, 0.02));
    c.setDelay(0);
  });

  testWidgets('Ritmi e metronomo entrano a 320 px con testo grande', (t) async {
    for (final light in [false, true]) {
      await openApp(t, size: const Size(320, 640), scale: 1.3);
      settings.update(() => settings.light = light);
      await open(t, 'rhythm');
      final e = exerciseOf<RhythmExercise>(t);
      for (final s in RhythmSub.values) {
        e.setSub(s);
        for (final m in ['mix', '7/8', '15/8', '4/4']) {
          e.selectMeter(m);
          await wait(t, 300);
          e.stop();
          await wait(t, 100);
          expect(t.takeException(), null, reason: '$s $m');
        }
      }
      await close(t);
      await open(t, 'metro');
      for (final m in MetroMode.values) {
        metro.change(() => metro.mode = m);
        await wait(t, 200);
        expect(t.takeException(), null, reason: '$m');
      }
      metro.change(() => metro.mode = MetroMode.simple);
      await close(t);
    }
  });

  testWidgets('Fotografie: ritmi e metronomo', (t) async {
    final dir = Platform.environment['FOTO'];
    if (dir == null) return;
    await openApp(t, size: const Size(390, 1500));
    Future<void> shot(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('$dir/$name.png'));
    await open(t, 'rhythm');
    final e = exerciseOf<RhythmExercise>(t);
    for (final s in RhythmSub.values) {
      e.setSub(s);
      await wait(t, 700);
      if (s == RhythmSub.tap) {
        e.play();
        await wait(t, 700);
      }
      await shot('rhythm_${s.name}');
      e.stop();
    }
    await close(t);
    await open(t, 'metro');
    metro.start();
    for (final m in MetroMode.values) {
      metro.change(() => metro.mode = m);
      await wait(t, 700);
      await shot('metro_${m.name}');
    }
    metro.change(() => metro.mode = MetroMode.simple);
    await close(t);
  });
}
