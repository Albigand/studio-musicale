import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/audio/mic.dart';
import 'package:studio_musicale/audio/synth.dart';
import 'package:studio_musicale/core/i18n.dart';
import 'package:studio_musicale/core/info.dart';
import 'package:studio_musicale/core/music.dart' show data, instruments;
import 'package:studio_musicale/core/rhythm.dart' show rhythms;
import 'package:studio_musicale/core/settings.dart';
import 'package:studio_musicale/features/daily.dart';
import 'package:studio_musicale/features/metro.dart';
import 'package:studio_musicale/features/pitch.dart';
import 'package:studio_musicale/features/pulse.dart';
import 'package:studio_musicale/features/rhythm.dart';
import 'package:studio_musicale/features/voice.dart';
import 'package:studio_musicale/ui/info_page.dart';
import 'package:studio_musicale/ui/lesson_page.dart';
import 'package:studio_musicale/ui/lessons_tab.dart';
import 'package:studio_musicale/ui/mine_page.dart' show playerName;
import 'package:studio_musicale/ui/progress_page.dart';
import 'package:studio_musicale/ui/settings_page.dart';
import 'package:studio_musicale/ui/shell.dart';
import 'package:studio_musicale/ui/today_tab.dart';
import 'package:studio_musicale/ui/widgets.dart';

import 'support/app.dart';
import 'support/mic.dart';
import 'support/solve.dart';

/// Nomi propri, gradi degli accordi, unità di misura: uguali in ogni lingua.
bool _universal(String m) {
  final s = m.replaceFirst('~ ', '');
  return RegExp(r'^[IiVv♭♯–→/° ]+$').hasMatch(s) || RegExp(r'^[−+]?[\d.,–\s\u202f]*(BPM|Hz)$').hasMatch(s) || const {'Alberto Gandolfi', 'alberto.gandolfi05@gmail.com', 'TAP TAP', 'Blues', 'Drop D', 'Drop C', 'DADGAD', 'Banjo', 'Bouzouki', ...['Grave', 'Largo', 'Adagio', 'Andante', 'Moderato', 'Allegro', 'Presto', 'Prestissimo'], ...['Rock', 'Backbeat', 'Reggaeton', 'Dembow', 'Bulería', 'Flamenco', 'Rachenitsa', 'Kalamatianos', 'Karsilama']}.contains(s) ||
      s.split(RegExp(r' – |, | m\b')).every((n) => n.isEmpty || RegExp(r'^(Do|Dó|Re|Ré|Mi|Fa|Fá|Sol|La|Lá|Si|[A-H])[♯♭]?-?\d?$').hasMatch(n));
}

/// Frasi già tradotte che entrano come pezzo di un'altra: non sono mancanze.
bool _alreadyDone(String m) => m.startsWith('~ ') && _done.contains(m.substring(2));
final _done = <String>{};

/// Ritmi con un nome internazionale (Tresillo, Bossa Nova…): il sito stesso non li traduce.
final _rhythms = {for (final r in rhythms) ...r.name.split(RegExp(r' / '))};

/// Ogni schermata in ogni lingua, su uno schermo stretto con testo grande: nessuna frase senza traduzione, nulla che esca dai bordi.
void main() {
  setUpAll(() async {
    await loadFonts();
    newMic = FakeMic.new;
  });

  for (final code in Platform.environment['LINGUE']?.split(',') ?? I18n.languages.keys) {
    testWidgets('Tutta l\'app in $code', (t) async {
      final photos = Platform.environment['FOTO'];
      // MISURA=800x360 SCALA=2 TEMA=chiaro per provare altri schermi
      final env = Platform.environment, box = env['MISURA']?.split('x').map(double.parse).toList() ?? (photos == null ? [320.0, 640.0] : [390.0, 844.0]);
      await openApp(t, size: Size(box[0], box[1]), scale: double.parse(env['SCALA'] ?? (photos == null ? '1.3' : '1')), language: code);
      settings.update(() => settings.light = env['TEMA'] == 'chiaro');
      PitchTracker.clock = () => synth.out.rawTime;
      FakeMic.denied = false;
      lang.misses.clear();
      final broken = <String>{};
      Future<void> look(String where) async {
        await t.pump(const Duration(milliseconds: 50));
        // si scorre tutto: le liste costruiscono solo ciò che si vede
        for (final list in find.byType(Scrollable).evaluate().toList()) {
          if (!list.mounted) continue;
          final p = ((list as StatefulElement).state as ScrollableState).position;
          if (p.axis != Axis.vertical) continue;
          for (var y = 0.0; p.hasContentDimensions && y < p.maxScrollExtent; y += 300) {
            p.jumpTo(y);
            await t.pump();
          }
          if (p.hasContentDimensions) p.jumpTo(0);
          await t.pump();
        }
        for (final x in find.byType(RichText).evaluate()) {
          final p = x.renderObject! as RenderParagraph;
          if (p.hasSize && p.overflow != TextOverflow.ellipsis && !_universal(p.text.toPlainText()) && !p.text.toPlainText().contains('@') && p.getMinIntrinsicWidth(double.infinity) > p.size.width + 0.5) broken.add('$where: parola spezzata in «${p.text.toPlainText()}»');
        }
        final e = t.takeException();
        if (e != null) broken.add('$where: ${'$e'.split('\n').first}');
        if (photos != null) await expectLater(find.byType(MaterialApp), matchesGoldenFile('$photos/${code}_${where.replaceAll(RegExp(r'[^a-z0-9]+', caseSensitive: false), '_')}.png'));
      }

      Future<void> push(Widget page) async {
        t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => page));
        await wait(t, 500);
      }

      /// Apre tutti i pannelli chiusi.
      Future<void> unfold() async {
        for (final f in find.byType(Fold).evaluate().toList()) {
          final icon = find.descendant(of: find.byWidget(f.widget), matching: find.byIcon(Icons.expand_more));
          if (icon.evaluate().isEmpty) continue;
          await t.ensureVisible(icon.first);
          await t.tap(icon.first, warnIfMissed: false);
          await t.pump(const Duration(milliseconds: 300));
        }
      }

      for (var i = 0; i < 4; i++) {
        shellTab.value = i;
        await wait(t, 200);
        await look('scheda $i');
      }
      shellTab.value = 0;
      await push(const SettingsPage());
      await unfold();
      await look('impostazioni');
      await close(t);
      for (final id in infoPages.keys) {
        await push(InfoPage(id));
        await look(id);
        await close(t);
      }
      await push(const FeedbackPage());
      await look('suggerimenti');
      await close(t);

      for (final id in ['notes', 'intervals', 'chords', 'melody', 'cadence', 'rhythm', 'pulse', 'vocal']) {
        for (final level in photos != null ? ['medium'] : ['easy', 'medium', 'hard']) {
          settings.update(() => settings.difficulty = level);
          await open(t, id);
          final e = exerciseOf<Object>(t);
          if (e is VoiceExercise) {
            for (final s in VoiceSub.values) {
              e.setSub(s);
              await look('$id $level ${s.name}');
              await e.toggleMic();
              FakeMic.hz = synth.freq(e.target) * 1.1;
              await wait(t, 400);
              await look('$id $level ${s.name} stonato');
              await solve(t, e, true);
              await look('$id $level ${s.name} giusto');
              e.stopMic();
            }
          } else if (e is RhythmExercise) {
            for (final s in RhythmSub.values) {
              e.setSub(s);
              await t.pump();
              await unfold();
              await look('$id $level ${s.name}');
              if (s == RhythmSub.explore) {
                for (final m in ['mix', '6/8', '7/8', '15/16']) {
                  e.selectMeter(m);
                  await look('$id $level $m');
                }
                e.selectMeter('mix');
                continue;
              }
              for (final ok in [false, true]) {
                await solve(t, e, ok);
                await look('$id $level ${s.name} $ok');
                if (s == RhythmSub.dictation && !ok) {
                  e.verify();
                  await look('$id $level ${s.name} soluzione');
                }
                e.next(byButton: true);
                await t.pump();
              }
            }
          } else if (e is PulseExercise) {
            for (final s in PulseSub.values) {
              e.setSub(s);
              for (final low in [2.0, 12.0, 40.0, 150.0, 400.0, 900.0]) {
                if (s == PulseSub.song) break;
                e.setLow(low);
                await look('$id $level ${s.name} $low');
                e.bpm = !e.bpm;
              }
              await look('$id $level ${s.name}');
              if (s == PulseSub.poly) {
                for (final r in PulseExercise.ratioList) {
                  e.pick(ratio: r);
                  e.setLow(300);
                  await look('$id ${r.id}');
                }
              }
              if (s == PulseSub.chord) {
                for (final c in PulseExercise.chordList) {
                  e.pick(chord: c);
                  await look('$id ${c.id}');
                }
              }
              if (s == PulseSub.quiz) {
                for (final ok in [false, true]) {
                  await solve(t, e, ok);
                  await look('$id quiz $ok');
                  e.next();
                }
              }
              e.stop();
            }
          } else {
            for (final find in e is IntervalsExercise ? [true, false] : [true]) {
              if (e is IntervalsExercise) e.setMode(find);
              for (final ok in [false, true, true]) {
                await look('$id $level $find');
                await solve(t, e as dynamic, ok);
                await wait(t, 400);
                await look('$id $level $find $ok');
                (e as dynamic).next(byButton: true);
              }
            }
            if (e is MelodyExercise) {
              e.solve();
              await look('$id $level soluzione');
            }
          }
          expect(t.takeException(), null, reason: id);
          await close(t);
        }
      }
      settings.update(() => settings.difficulty = 'easy');

      for (final p in photos != null ? ['guitar'] : (data['players'] as Map).keys.cast<String>()) {
        settings.setPlayer(p);
        await open(t, 'mine');
        final m = find.byType(MaterialApp);
        expect(m, findsOneWidget);
        await look('strumento $p');
        await close(t);
        for (final g in settings.player.gens) {
          final e = MineExercise(gen: g);
          for (var k = 0; k < 8; k++) {
            e.next(autoPlay: false);
            tr(e.message);
            for (final c in e.q!.choices) {
              tr(c.label);
              if (c.sub != null) tr(c.sub!);
            }
            e.guess(k.isEven ? e.q!.answer : (e.q!.answer + 1) % e.q!.choices.length);
            tr(e.message);
          }
          e.dispose();
        }
      }
      settings.setPlayer(null);

      await open(t, 'metro');
      for (final m in MetroMode.values) {
        metro.change(() => metro.mode = m);
        metro.tweak(() => metro.ramp = true);
        metro.setGap('2+2');
        await unfold();
        await look('metronomo ${m.name}');
      }
      metro.start();
      for (var i = 0; i < 40; i++) {
        await wait(t, 200);
      }
      await look('metronomo acceso');
      metro.tap(0);
      await look('metronomo tocco');
      metro.stop();
      metro.tweak(() => metro.ramp = false);
      metro.setGap('off');
      for (final b in [25, 50, 63, 70, 90, 110, 130, 160, 185, 220, 300]) {
        metro.setBpm(b);
        tr(metro.tempoName);
      }
      metro.setBpm(100);
      await close(t);

      await open(t, 'tuner');
      await look('accordatore');
      await close(t);

      await push(const ProgressPage());
      await unfold();
      await look('progressi');
      await close(t);

      await push(DailyPage(DailySession(DailyPlan.today())));
      await look('programma');
      t.state<DailyPageState>(find.byType(DailyPage)).session
        ..results.first[0] = 1
        ..results.first[1] = 2;
      for (var k = 0; k < 8 && t.state<DailyPageState>(find.byType(DailyPage)).session.result == null; k++) {
        t.state<DailyPageState>(find.byType(DailyPage)).session.next();
        await wait(t, 100);
        await look('programma $k');
      }
      await close(t);
      shellTab.value = 2;
      await wait(t, 300);
      while (find.byType(LessonCover).evaluate().isEmpty) {
        await t.drag(find.byType(LessonsTab), const Offset(0, -200));
        await t.pump();
      }
      await t.ensureVisible(find.byType(LessonCover).first);
      await t.pump();
      await t.tap(find.byType(LessonCover).first);
      await wait(t, 700);
      t.state<LessonPageState>(find.byType(LessonPage)).player.pause();
      await look('lezione');
      await close(t);

      expect(broken, isEmpty);
      _done.addAll([for (final f in instruments.values) tr(f.name), for (final id in (data['players'] as Map).keys) tr(playerName('$id'))]);
      final left = [for (final m in lang.misses) if (!_universal(m) && !_alreadyDone(m) && !_rhythms.contains(m.replaceFirst('~ ', ''))) m];
      if (code != 'it') expect(left, isEmpty, reason: left.join('\n'));
    }, timeout: const Timeout(Duration(minutes: 10)));
  }
}
