import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/core/i18n.dart';
import 'package:studio_musicale/core/music.dart';
import 'package:studio_musicale/core/pitch.dart';
import 'package:studio_musicale/core/players.dart';
import 'package:studio_musicale/core/progress.dart';
import 'package:studio_musicale/core/rhythm.dart';
import 'package:studio_musicale/core/util.dart';

import 'support/oracle.dart';

num r6(num v) => num.parse(v.toStringAsFixed(6));
Object? sounds(List<Sound>? l) => l == null ? null : [for (final s in l) s.midi == null ? [r6(s.at), s.accent] : [r6(s.at), r6(s.midi!), s.dur]];
num whole(num v) => v == v.roundToDouble() ? v.toInt() : v;
Object? norm(Object? v) => v is List ? [for (final x in v) norm(x)] : v is num ? whole(v) : v is Map ? {for (final e in v.entries) e.key: norm(e.value)} : v;

void main() {
  late Json fx;
  setUpAll(() async {
    await setUpCore();
    fx = fixture('logic');
    now = () => DateTime(2026, 3, 14, 10);
  });
  setUp(() {
    notation = 'it';
    setLanguage('it');
  });

  test('note, intervalli, accordi, melodie e giri: stesse domande del sito', () {
    final progress = Progress();
    for (final c in fx['pitch']) {
      final s = PitchSetup(mode: c['mode'], instrument: c['inst'], difficulty: c['diff'], rootPc: c['root'], octave: c['oct']);
      final what = '${c['mode']} ${c['inst']} ${c['diff']} ${c['root']}';
      eq({'min': s.octaveBounds.min, 'max': s.octaveBounds.max}, c['bounds'], '$what limiti');
      eq(s.notes, c['notes'], '$what note');
      eq(s.playable, c['playable'], '$what estraibili');
      seed(c['seed']);
      int? note;
      ({int root, Interval type})? interval;
      ({int root, Chord type})? chord;
      var melody = <int>[];
      CadenceType? cadence;
      final got = [];
      for (var i = 0; i < 5; i++) {
        switch (s.mode) {
          case 'notes':
            got.add(note = s.pickNote(progress, note));
          case 'intervals':
            interval = s.pickInterval(progress, interval);
            got.add([interval.root, interval.type.id]);
          case 'chords':
            chord = s.pickChord(progress, chord);
            got.add([chord.root, chord.type.id]);
          case 'melody':
            final scale = melodyScale(s.difficulty);
            melody = s.pickMelody(scale, melody);
            got.add([scale.id, ...melody]);
          case 'cadence':
            final p = pickCadence(progress, s.difficulty, cadence);
            cadence = p.target;
            got.add([p.target.seq, for (final o in p.options) o.seq]);
        }
      }
      eq(got, c['got'], what);
    }
  });

  test('Il Mio Strumento: stesse domande, risposte, spiegazioni e suoni', () {
    for (final c in fx['gens']) {
      notation = c['notation'];
      seed(c['seed']);
      final player = Player(c['who']);
      expect(player.gens, contains(c['gen']));
      for (final want in c['list']) {
        final q = makeQuestion(c['gen'], player, 'piano', c['diff']);
        final got = {
          'text': q.text, 'explain': q.explain, 'answer': q.answer, 'silent': q.silent, 'play': sounds(q.play),
          'choices': [for (final x in q.choices) [x.label, x.sub, sounds(x.play)]],
        };
        eq(norm(got), norm(want), '${c['who']} ${c['gen']} ${c['diff']}');
        expect(q.sound, c['sound']);
      }
    }
  });

  test('ritmi: tempi, raggruppamenti, codici condivisi', () {
    for (final MapEntry(key: sig, value: want) in (fx['meters'] as Map).entries) {
      final (n, d) = parseSig(sig);
      eq([for (final r in meterRhythms(sig)) {'id': r.id, 'name': r.name, 'a': r.a, 'info': r.info, 'div': r.div, 'groups': r.groups ?? defaultGroups(n, d)}], want, sig);
    }
    eq([for (var i = 0; i < 17; i++) groupings(i)], fx['groupings'], 'raggruppamenti');
    Json? j(RhythmDef? r) => r == null ? null : {'id': r.id, 'sig': r.sig, 'groups': r.groups, 'a': r.a, 'b': r.b, 'sound': r.sound, 'soundB': r.soundB, 'group': r.group, 'name': r.name, 'bpm': r.bpm, 'code': r.code, 'info': r.info};
    for (final [code, want] in (fx['bad'] as List).cast<List>()) {
      eq(j(decodeRhythm(code)), want, code);
    }
    final r = decodeRhythm(fx['mine'][0]['code'])!;
    eq(j(r), fx['mine'][0], 'ritmo salvato');
    expect(encodeRhythm(r.name, Meter.of(r), toBits(r.a), toBits(r.b!), r.bpm!, r.sound, r.soundB), r.code);
  });

  test('nomi delle note e scale', () {
    for (final n in ['it', 'en']) {
      for (var root = 0; root < 12; root++) {
        notation = n;
        eq([for (final c in cadences) [cadenceChordNames(c, root), cadenceVoicing(c, root)]], fx['names']['$n$root'], 'giri $n $root');
        eq([
          for (final s in scales)
            if (s.up.length == 7)
              () {
                final f = makeSpeller(root, [for (final (i, x) in s.up.indexed) (i, x)]);
                return [s.id, for (var i = 0; i < 26; i++) f(47 + i)];
              }(),
        ], fx['names']['$n${root}s'], 'nomi $n $root');
      }
    }
    for (final [id, pattern, octaves, sd, want] in (fx['seqs'] as List).cast<List>()) {
      seed(sd);
      eq([for (final x in buildScaleSequence(scales.firstWhere((s) => s.id == id), pattern, octaves)) [x.degree, x.semis]], want, '$id $pattern $octaves');
    }
  });

  test('punteggio, progressi, programma del giorno e salvataggio', () {
    final stats = Stats(), progress = Progress()..load();
    void plans(int after) {
      for (final [n, who, voice, day, want] in (fx['plans'] as List).cast<List>()) {
        if (n == after) eq(makePlan(day, voice, Player(who), progress), want, 'programma $who $voice $day');
      }
    }

    plans(0);
    for (final a in fx['answers']) {
      final t = (a['t'] as List).cast<String>();
      if (a['first']) progress.log((t[0], t[1], t[2]), a['ok']);
      stats.answer(a['ok'], a['pts'], a['first']);
      eq(stats.toJson(), a['stats'], 'punteggio');
    }
    plans(260);
    eq([for (final t in progress.weak()) [t.area, t.id, t.now]], fx['weak'], 'punti deboli');
    eq(progress.toJson(), fx['progress'], 'progressi');
    progress.weighted = true;
    seed(9);
    eq([for (var i = 0; i < 200; i++) progress.pick(intervalTypes, 'intervals', (t) => t.id).id], fx['weighted'], 'scelta pesata');

    // STUDIO1: dal sito all'app e ritorno
    final p2 = Progress(), s2 = Stats();
    expect(importCode('ecco: ${fx['save']}', p2, s2), isTrue);
    expect(exportCode(p2, s2), fx['save']);
    expect(importCode('STUDIO1:rotto', p2, s2), isFalse);
    expect(importCode('', p2, s2), isFalse);
    // testo ostile: niente di vuoto, enorme o senza forma deve entrare o rompere le pagine
    String code(Object? v) => 'STUDIO1:${base64.encode(utf8.encode(jsonEncode(v)))}';
    final before = jsonEncode(p2.toJson());
    for (final bad in [code({}), code([]), code({'p': 1, 's': {}}), 'STUDIO1:${'A' * 2000000}']) {
      expect(importCode(bad, p2, s2), isFalse);
      expect(jsonEncode(p2.toJson()), before);
    }
    final p3 = Progress(), s3 = Stats();
    expect(importCode(code({'p': {'topics': {'notes': {'tot': 3, 'last': '000'}, 'notes|1': {'tot': 1e300, 'ok': 'x', 'last': 7, 'name': [1]}}, 'days': {'2026-01-01': 'x'}}, 's': {'score': 1e300}}), p3, s3), isTrue);
    p3.log(('notes', '1', 'Do'), true);
    expect([for (final t in p3.topics()) (t.id, t.tot)], [('1', 1000000001)]);
    expect(importCode(fx['save'], p2, s2), isTrue);
    // e resta dopo il riavvio
    expect(jsonEncode((Progress()..load()).toJson()), jsonEncode(p2.toJson()));
  });

  test('traduzioni: identiche al sito in 5 lingue', () {
    final corpus = (fx['corpus'] as List).cast<String>();
    for (final code in ['en', 'fr', 'de', 'es', 'pt']) {
      setLanguage(code);
      final want = fx['tr'][code];
      eq(noteNames, want['notes'], 'note $code');
      eq(letters, want['letters'], 'lettere $code');
      for (var i = 0; i < corpus.length; i++) {
        eq(tr(corpus[i]), want['t'][i], '$code «${corpus[i]}»');
      }
    }
  });
}
