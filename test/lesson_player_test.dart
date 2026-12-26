import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/features/lesson.dart';
import 'package:studio_musicale/ui/lesson_page.dart';
import 'package:studio_musicale/ui/lessons_tab.dart';
import 'package:studio_musicale/ui/shell.dart';

import 'support/app.dart';

void main() {
  setUpAll(loadFonts);

  Future<LessonPlayer> openFirst(WidgetTester t) async {
    shellTab.value = 2;
    await wait(t, 200);
    await t.tap(find.byType(LessonCover).first);
    await wait(t, 700);
    return t.state<LessonPageState>(find.byType(LessonPage)).player;
  }

  testWidgets('I comandi del video restano sopra la barra a tre tasti', (t) async {
    await openApp(t);
    t.view.padding = FakeViewPadding(top: 37 * t.view.devicePixelRatio, bottom: 48 * t.view.devicePixelRatio);
    t.view.viewPadding = t.view.padding;
    addTearDown(t.view.reset);
    final p = await openFirst(t);
    final screen = t.view.physicalSize.height / t.view.devicePixelRatio;
    expect(t.getRect(find.byIcon(Icons.fullscreen)).bottom, lessThan(screen - 48));
    p.pause();
    await close(t);
  });

  testWidgets('La lezione segue l\'audio: pausa, salti, velocità, lingua, fine', (t) async {
    final out = await openApp(t);
    final p = await openFirst(t);
    expect(out.tracks.single.asset, 'audio/it/note.mp3');
    expect(p.playing, true);
    await wait(t, 2000);
    expect(p.time.value, closeTo(out.tracks.single.position, 0.06));
    await t.tap(find.byType(LessonVideo));
    await wait(t, 300);
    final still = p.time.value;
    expect(p.playing || out.tracks.single.running, false);
    await wait(t, 500);
    expect(p.time.value, still);
    p.seek(20);
    p.play();
    await wait(t, 500);
    expect(p.time.value, closeTo(20.5, 0.15));
    p.cycleSpeed();
    expect(lessons.speed, 1.25);
    await wait(t, 1000);
    expect(p.time.value, closeTo(21.75, 0.2));
    p.setLanguage('fr');
    await wait(t, 300);
    expect(out.tracks.first.disposed, true);
    expect(out.tracks.last.asset, 'audio/fr/note.mp3');
    expect(p.playing, true);
    p.seek(p.duration - 1);
    await wait(t, 1500);
    expect(p.playing, false);
    expect(lessons.seen, {'note'});
    p.play();
    expect(p.time.value, 0);
    await close(t);
    await wait(t, 600); // la pagina si butta a fine animazione
    expect(out.tracks.last.disposed, true);
    expect(find.text('1 di 30 viste'), findsOneWidget);
    lessons.language = 'it';
    lessons.update(() => lessons.speed = 1);
  });

  testWidgets('Senza audio il video va avanti con i sottotitoli', (t) async {
    final out = await openApp(t);
    out.broken = true;
    final p = await openFirst(t);
    await wait(t, 1000);
    expect(p.silent, true);
    expect(p.time.value, greaterThan(0.8));
    expect(find.textContaining('L\'audio di questa lezione non si apre'), findsOneWidget);
    await close(t);
  });

  testWidgets('App in secondo piano: la lezione si ferma', (t) async {
    final out = await openApp(t);
    final p = await openFirst(t);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    expect(p.playing || out.tracks.single.running, false);
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await close(t);
  });

  testWidgets('Elenco e lettore a 320 px con testo grande; fotografie', (t) async {
    final dir = Platform.environment['FOTO'];
    for (final photo in [false, if (dir != null) true]) {
      await t.pumpWidget(const SizedBox());
      await openApp(t, size: photo ? const Size(390, 844) : const Size(320, 640), scale: photo ? 1 : 1.3);
      Future<void> shot(String n) async {
        expect(t.takeException(), null, reason: n);
        if (photo) await expectLater(find.byType(MaterialApp), matchesGoldenFile('$dir/$n.png'));
      }

      shellTab.value = 2;
      await wait(t, 200);
      await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
      await wait(t, 200);
      await shot('lezioni');
      final p = await openFirst(t);
      p.seek(18.5);
      await wait(t, 500);
      await shot('lezione');
      await t.drag(find.byType(ListView).last, const Offset(0, -640));
      await wait(t, 300);
      await shot('lezione_testo');
      await t.drag(find.byType(ListView).last, const Offset(0, 640));
      await wait(t, 300);
      await t.tap(find.byIcon(Icons.fullscreen));
      await wait(t, 500);
      await shot('lezione_intero');
      final before = p.time.value;
      await wait(t, 1000);
      expect(p.time.value, greaterThan(before + 0.8), reason: 'a schermo intero il video deve andare avanti');
      await t.tap(find.byIcon(Icons.fullscreen_exit));
      await wait(t, 500);
      p.pause();
      await close(t);
    }
  });
}
