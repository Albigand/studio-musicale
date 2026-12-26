import 'dart:convert';

import 'package:flutter/services.dart';

import 'i18n.dart';
import 'util.dart';

typedef Json = Map<String, dynamic>;

/// Dati estratti dal sito con tool/extract.mjs.
late Json data;
late Json _i18n;

Future<void> loadData() async {
  data = jsonDecode(await rootBundle.loadString('assets/data/data.json')) as Json;
  _i18n = jsonDecode(await rootBundle.loadString('assets/data/i18n.json')) as Json;
  // frasi che il sito non ha: ogni voce porta le traduzioni nell'ordine en, fr, de, es, pt
  (jsonDecode(await rootBundle.loadString('assets/data/i18n_app.json')) as Json).forEach((k, v) {
    if (v is! List) return;
    (_i18n['keys'] as List).add(k);
    for (final (i, code) in const ['en', 'fr', 'de', 'es', 'pt'].indexed) {
      (_i18n['tables'][code] as List).add(v[i]);
    }
  });
  setLanguage('it');
}

List<String> _strings(dynamic l) => [for (final x in l as List) x as String];
List<int> ints(dynamic l) => [for (final x in l as List) x as int];

late Map<String, List<String>> noteNames, letters;

/// Cambia lingua e, con lei, i nomi delle note: Ré in francese, Dó in portoghese, H in tedesco.
void setLanguage(String code) {
  lang = code == 'it' ? I18n('it') : I18n(code, _strings(_i18n['keys']), _strings(_i18n['tables'][code]));
  String f(String x, String k) => switch (code) {
        'fr' when k == 'it' => x.replaceFirst('Re', 'Ré'),
        'pt' when k == 'it' => x.replaceFirst('Do', 'Dó').replaceFirst('Re', 'Ré').replaceFirst('Fa', 'Fá').replaceFirst('La', 'Lá'),
        'de' when k == 'en' && x == 'B' => 'H',
        _ => x,
      };
  Map<String, List<String>> names(String key) => {for (final k in ['it', 'en']) k: [for (final n in _strings(data[key][k])) f(n, k)]};
  noteNames = names('noteNames');
  letters = names('letters');
}

/// Notazione scelta: 'it' (Do Re Mi) oppure 'en' (C D E).
String notation = 'it';

int pc(int midi) => midi % 12; // in Dart il resto non è mai negativo
bool isBlack(int midi) => const {1, 3, 6, 8, 10}.contains(pc(midi));
String pcName(int midi) => noteNames[notation]![pc(midi)];
String midiName(int midi) => '${pcName(midi)}${(midi / 12).floor() - 1}';

const majorOffsets = [0, 2, 4, 5, 7, 9, 11];
const levels = {'easy': ['easy'], 'medium': ['easy', 'medium'], 'hard': ['easy', 'medium', 'hard']};

class Interval {
  Interval(Json j) : id = j['id'], name = j['name'], symbol = j['symbol'], semitones = j['semitones'], level = j['minDiff'];
  final String id, name, symbol, level;
  final int semitones;
  String get un => id == 'TT' ? 'un ' : (id == 'P8' ? "un'" : 'una ');
  String get il => id == 'TT' ? 'il ' : (id == 'P8' ? "l'" : 'la ');
}

class Chord {
  Chord(Json j) : id = j['id'], name = j['name'], symbol = j['symbol'], formula = j['formula'], intervals = ints(j['intervals']), level = j['minDiff'];
  final String id, name, symbol, formula, level;
  final List<int> intervals;
}

class Scale {
  Scale(Json j) : id = j['id'], group = j['group'], name = j['name'], up = ints(j['up']), down = j['down'] == null ? null : ints(j['down']), letters = j['letters'] == null ? null : ints(j['letters']), info = j['info'];
  final String id, group, name, info;
  final List<int> up;

  /// down: forma discendente, se diversa. letters: lettera di ogni grado, se la scala ne salta.
  final List<int>? down, letters;

  /// Nome senza la parentesi, minuscolo: «maggiore».
  String get plain => name.replaceFirst(RegExp(r' \(.*'), '').toLowerCase();
}

class CadenceType {
  CadenceType(Json j) : seq = j['seq'], name = j['name'], level = j['level'], info = j['info'];
  final String seq, name, level, info;
  List<String> get degrees => seq.split(' ');
  String get roman => degrees.join(' – ');
}

class Instrument {
  Instrument(this.id, Json j)
      : name = j['name'], of = j['of'], family = j['family'], defaultOctave = j['defaultOctave'],
        oct = j['oct'] == null ? null : ints(j['oct']),
        range = j['range'] == null ? null : (min: j['range']['min'] as int, max: j['range']['max'] as int),
        reads = j['reads'] ?? 0, key = j['key'] ?? 0;
  final String id, name, of, family;
  final int defaultOctave, reads, key;
  final List<int>? oct;
  final ({int min, int max})? range;
}

final List<Interval> intervalTypes = [for (final j in data['intervals']) Interval(j)];
final List<Chord> chordTypes = [for (final j in data['chords']) Chord(j)];
final List<Scale> scales = [for (final j in data['scales']) Scale(j)];
final List<CadenceType> cadences = [for (final j in data['cadences']) CadenceType(j)];
final Map<String, Instrument> instruments = (data['instruments'] as Json).map((k, v) => MapEntry(k, Instrument(k, v)));

/// Corde a vuoto: il numero di corde scelto resta salvato.
class Strings {
  static const _key = 'studioStrings_v1';
  static Json get _sets => data['stringSets'];
  static List<int> counts(String? inst) => [for (final k in ((_sets[inst] ?? {}) as Map).keys) int.parse(k as String)]..sort();
  static int count(String? inst) {
    final all = counts(inst);
    if (all.isEmpty) return 0;
    final n = int.tryParse('${Store.map(_key)[inst]}');
    return all.contains(n) ? n! : all.first;
  }

  static List<int> open(String? inst) => _sets[inst] == null ? const [] : ints(_sets[inst]['${count(inst)}']);
  static void set(String inst, int n) => Store.write(_key, {...Store.map(_key), inst: n});
}

({int min, int max})? rangeOf(String inst) {
  final open = Strings.open(inst), meta = instruments[inst]!;
  if (open.isEmpty) return meta.range;
  final s = [...open]..sort();
  return (min: s.first, max: s.last + (meta.family == 'bowed' ? 7 : 12));
}

/// Nomi corretti dei gradi: in Do minore la terza è Mi♭, non Re♯. degrees = (lettera 0-6, semitoni).
String Function(int midi) makeSpeller(int rootPc, List<(int, int)> degrees) {
  ({Map<int, (int, int)> map, int cost}) attempt(int rootLetter) {
    final map = <int, (int, int)>{};
    var cost = 0;
    for (final (l, semis) in [(0, 0), ...degrees]) {
      final letter = (rootLetter + l) % 7, p = (rootPc + semis) % 12;
      final acc = ((p - majorOffsets[letter] + 18) % 12) - 6;
      if (map.containsKey(p)) continue;
      map[p] = (letter, acc);
      cost += acc.abs() + (acc.abs() > 1 ? 10 : 0);
    }
    return (map: map, cost: cost);
  }

  final want = majorOffsets.contains(rootPc) ? 0 : 1;
  final options = stableSorted([
    for (var l = 0; l < 7; l++)
      if ((((rootPc - majorOffsets[l] + 18) % 12) - 6).abs() == want) attempt(l),
  ], (a, b) => a.cost - b.cost);
  final map = options.first.map;
  return (midi) {
    final n = map[pc(midi)];
    if (n == null) return midiName(midi);
    final (letter, acc) = n;
    final sign = acc > 0 ? '♯' * acc : '♭' * -acc;
    // l'ottava segue la lettera, non il tasto: Do♭4 è il Si3 del pianoforte
    return '${letters[notation]![letter]}$sign${((midi - acc) / 12).floor() - 1}';
  };
}

List<({int degree, int semis})> buildScaleSequence(Scale scale, String pattern, int octaves) {
  final len = scale.up.length, top = len * octaves;
  final seq = <({int degree, int semis})>[];
  void add(int d, [bool down = false]) {
    final set = down && scale.down != null ? scale.down! : scale.up;
    final semis = set[d % len] + 12 * (d ~/ len);
    if (seq.isEmpty || seq.last.semis != semis) seq.add((degree: d + 1, semis: semis)); // niente note ribattute
  }

  switch (pattern) {
    case 'steps':
      for (var d = 0; d <= top; d++) {
        add(d);
      }
      for (var d = top - 1; d >= 0; d--) {
        add(d, true);
      }
    case 'groups' || 'thirds':
      final shape = pattern == 'groups' ? [0, 1, 2] : [0, 2, 4], reach = shape[2];
      for (var s = 0; s + reach <= top; s++) {
        for (final k in shape) {
          add(s + k);
        }
      }
      for (var s = top; s - reach >= 0; s--) {
        for (final k in shape) {
          add(s - k, true);
        }
      }
    case 'modes':
      final arp = [0, 2, 4, 6, len, 6, 4, 2, 0, 2, 4, 6, len + 1, 6, 4, 2, 0].where((k) => len == 7 || k == len || k == len + 1 || k < len).toList();
      for (var s = 0; s < len; s++) {
        for (final k in arp) {
          add(s + k);
        }
      }
      add(len);
    default:
      var d = 0;
      add(0);
      while (seq.length < 8 * octaves + 7) {
        final n = randInt(top + 1);
        if (n != d && (n - d).abs() <= 5) {
          add(n);
          d = n;
        }
      }
      if (d != 0) add(0);
  }
  return seq;
}

// ---------------------------------------------------------------- melodie e giri

Scale melodyScale(String level) {
  final id = pickOne(_strings(data['melodyScales'][level]));
  return scales.firstWhere((s) => s.id == id);
}

List<int> scaleNotes(int root, Scale scale) => [for (final s in scale.up) root + s, root + 12];

/// Passeggiata casuale sulle note disponibili, con salti più ampi ai livelli alti.
List<int> makeMelody(List<int> pool, int rootPc, String level) {
  final leap = {'easy': 2, 'medium': 4, 'hard': 5}[level]!;
  final tonics = [for (var i = 0; i < pool.length; i++) if (pool[i] % 12 == rootPc) i];
  var i = tonics.isEmpty ? 0 : pickOne(tonics);
  final out = [pool[i]];
  while (out.length < (data['melodyLength'][level] as int).clamp(0, 12)) {
    final step = 1 + (random() * random() * leap).floor();
    final j = i + (random() < 0.5 ? -step : step);
    if (j < 0 || j >= pool.length) continue;
    i = j;
    out.add(pool[i]);
  }
  return out;
}

(int, int, bool) degreeChord(String degree) {
  final d = data['degreeChords'][degree] as List;
  return (d[0] as int, d[1] as int, d[2] == 'M');
}

List<List<int>> cadenceVoicing(CadenceType c, int rootPc) => [
      for (final d in c.degrees)
        () {
          final (_, semis, major) = degreeChord(d);
          final low = 36 + rootPc + semis, bass = low >= 50 ? low - 12 : low;
          final upper = [for (final k in [0, major ? 4 : 3, 7]) 56 + (((rootPc + semis + k) % 12 - 56 % 12 + 12) % 12)]..sort();
          return [bass, ...upper];
        }(),
    ];

List<String> cadenceChordNames(CadenceType c, int rootPc) {
  final degs = [for (final d in c.degrees) degreeChord(d)];
  final spell = makeSpeller(rootPc, [for (final (l, s, _) in degs) (l, s)]);
  return [for (final (_, s, major) in degs) spell(60 + rootPc + s).replaceFirst(RegExp(r'-?\d+$'), '') + (major ? '' : ' m')];
}
