import 'dart:math';

import 'music.dart';
import 'util.dart';

/// Un ritmo: 'x' = colpo, '.' = silenzio; [a] voce principale, [b] seconda voce.
class RhythmDef {
  const RhythmDef({required this.id, required this.name, required this.group, required this.a, this.b, this.sig, this.beat, this.groups, this.level, this.tap,
      this.sound, this.soundB, this.info = '', this.bpm, this.code});
  factory RhythmDef.fromJson(Json j) => RhythmDef(
      id: j['id'], name: j['name'], group: j['group'], a: j['a'], b: j['b'], sig: j['sig'], beat: j['beat'],
      groups: j['groups'] == null ? null : ints(j['groups']), level: j['level'], tap: j['tap'], sound: j['sound'], soundB: j['soundB'], info: j['info'] ?? '');

  final String id, name, group, a, info;
  final String? b, sig, level, tap, sound, soundB, code;
  final int? beat, bpm;
  final List<int>? groups;

  String get meter => sig ?? (beat == 3 ? '12/8' : a.length == 12 ? '3/4' : '4/4');
  int get div => max(1, jsRound(a.length / parseSig(meter).$1));

  RhythmDef copyWith({String? a, String? b, String? sound}) => RhythmDef(id: id, name: name, group: group, a: a ?? this.a, b: b ?? this.b, sig: sig, beat: beat,
      groups: groups, level: level, tap: tap, sound: sound ?? this.sound, soundB: soundB, info: info, bpm: bpm, code: code);
}

final List<RhythmDef> rhythms = [for (final j in data['rhythms']) RhythmDef.fromJson(j)];
RhythmDef rhythmById(String id) => rhythms.firstWhere((r) => r.id == id);
final List<String> tapOrder = [for (final x in data['tapOrder']) x as String];
final List<String> meters = [for (final x in data['meters']) x as String];

(int, int) parseSig(String s) {
  final p = s.split('/');
  return (int.parse(p[0]), int.parse(p[1]));
}

List<bool> toBits(String s) => [for (var i = 0; i < s.length; i++) s[i] == 'x'];
String toText(List<bool> bits) => bits.map((v) => v ? 'x' : '.').join();
bool isCompound(int num, int den) => den > 4 && num % 3 == 0;

/// Tempi in cui il raggruppamento non è scontato e va scelto (o indovinato).
bool hasGroupings(int num, int den) => num >= 5 && !(den > 4 && (num == 6 || num == 12));

/// Tutti i modi di scrivere n come somma di 2 e 3.
List<List<int>> groupings(int n) => n == 0
    ? [[]]
    : [
        for (final k in [2, 3])
          if (k <= n)
            for (final rest in groupings(n - k)) [k, ...rest],
      ];

List<int> defaultGroups(int num, int den) {
  if (isCompound(num, den)) return List.filled(num ~/ 3, 3);
  if (num < 4) return [num];
  if (num == 4) return den == 4 ? [4] : [2, 2];
  if (num == 5 && den == 4) return [3, 2];
  return num.isOdd ? [...List.filled((num - 3) ~/ 2, 2), 3] : List.filled(num ~/ 2, 2);
}

List<int> starts(List<int> groups) {
  var s = 0;
  return [for (final g in groups) (s += g) - g];
}

/// Impronta di un ritmo: la posizione dei colpi nel giro, qualunque sia il numero di passi.
String hitsKey(List<bool> bits) => [for (var i = 0; i < bits.length; i++) if (bits[i]) (i / bits.length).toStringAsFixed(4)].join(',');

final _meterCache = <String, List<RhythmDef>>{};

/// Ritmi disponibili in un tempo: quelli con un nome più quelli ricavati dai raggruppamenti.
List<RhythmDef> meterRhythms(String sig) {
  final cached = _meterCache[sig];
  if (cached != null) return cached;
  final (num, den) = parseSig(sig);
  final list = rhythms.where((r) => r.meter == sig).toList();
  final seen = {for (final r in list) hitsKey(toBits(r.a))};
  final div = den == 4 ? (num <= 4 ? 4 : 2) : 1;
  void make(String id, String name, Iterable<int> on, List<int> groups, String info) {
    final hits = on.toSet();
    final a = [for (var i = 0; i < num * div; i++) i % div == 0 && hits.contains(i ~/ div)];
    if (!seen.add(hitsKey(a))) return;
    list.add(RhythmDef(id: '$sig:$id', sig: sig, name: name, group: 'gen', a: toText(a), groups: groups, sound: 'clave', level: 'easy', info: info));
  }

  final unit = den == 4 ? 'quarti' : den == 8 ? 'ottavi' : 'sedicesimi';
  if (hasGroupings(num, den)) {
    for (final g in groupings(num)) {
      final txt = g.join('+'), known = den > 4 ? data['groupingNames']['$num:$txt'] as String? : null;
      make(txt, known != null ? '$known ($txt)' : txt, starts(g), g,
          '$num $unit contati così: $txt. I gruppi da tre sono i passi lunghi, quelli da due i passi corti.${known != null ? ' È il passo di una danza tradizionale dei Balcani o della Grecia e della Turchia.' : ''}');
    }
  }
  final dg = defaultGroups(num, den);
  make('all', 'Tutti ${den == 8 ? 'gli' : 'i'} $unit', [for (var i = 0; i < num; i++) i], dg,
      '$num colpi uguali: un poligono regolare. Serve a sentire quanto è lunga la battuta.');
  for (var k = min(num - 1, 6); k >= 2 && list.length < 5; k--) {
    make('e$k', '$k colpi su $num', [for (var i = 0; i < k; i++) (i * num) ~/ k], dg, '$k colpi sparsi nel modo più regolare possibile su $num $unit.');
  }
  for (var k = 0; k < num && list.length < 4; k++) {
    make('o$k', k > 0 ? '1 e ${k + 1}' : 'Solo l\'uno', k > 0 ? [0, k] : [0], dg, 'Pochi colpi: conta i silenzi.');
  }
  return _meterCache[sig] = list;
}

/// Una battuta: quanti passi, dove batte il metronomo, dove cadono gli accenti.
class Meter {
  Meter(this.num, this.den, this.div, [List<int>? groups]) : groups = groups ?? defaultGroups(num, den) {
    strong = {for (final s in starts(this.groups)) s * div};
    pulses = den == 4 ? {for (var i = 0; i < num; i++) i * div} : strong;
  }
  factory Meter.of(RhythmDef r) {
    final (num, den) = parseSig(r.meter);
    return Meter(num, den, r.div, r.groups);
  }
  final int num, den, div;
  final List<int> groups;
  late final Set<int> strong, pulses;
  int get steps => num * div;
  String get sig => '$num/$den';

  /// Passi per ogni BPM: semiminime nei quarti, gruppi di tre nei composti, coppie negli irregolari.
  int get beat => (den == 4 ? 1 : isCompound(num, den) ? 3 : 2) * div;
  String get unit => den == 4 ? '♩' : den == 8 ? (isCompound(num, den) ? '♩.' : '♩') : (isCompound(num, den) ? '♪.' : '♪');
}

/// Distanze (in passi) fra un colpo e il successivo, girando intorno al cerchio.
List<int> gaps(List<bool> bits) {
  final on = [for (var i = 0; i < bits.length; i++) if (bits[i]) i];
  return [for (var i = 0; i < on.length; i++) (on[(i + 1) % on.length] - on[i] + bits.length - 1) % bits.length + 1];
}

bool isSymmetric(List<bool> bits) {
  final n = bits.length;
  for (var axis = 0; axis < n; axis++) {
    var ok = true;
    for (var i = 0; i < n && ok; i++) {
      ok = bits[i] == bits[(axis - i + n) % n];
    }
    if (ok) return true;
  }
  return false;
}

RhythmDef randomPattern(String sig, int div, int hits) {
  final n = parseSig(sig).$1 * div;
  final bits = List.filled(n, false)..[0] = true;
  for (final i in shuffled([for (var i = 1; i < n; i++) i]).take(min(hits, n - 1) - 1)) {
    bits[i] = true;
  }
  return RhythmDef(id: '', name: 'Ritmo a sorpresa', group: '', a: toText(bits), sig: sig, sound: 'clave');
}

// ---------------------------------------------------------------- codici da condividere
// RITMO-battiti-figura-divisioni-gruppi-voce1-voce2-bpm-suono1-suono2-nome

const drumSounds = ['clave', 'kick', 'snare', 'hat', 'wood', 'woodhi', 'cow'];
String cleanRhythmName(String? s) {
  var t = (s ?? '').replaceAll(RegExp('[<>&"\'`\\\\]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.length > 40) t = t.substring(0, 40);
  return t.isEmpty ? 'Ritmo senza nome' : t;
}

String _hex(List<bool> bits) => int.parse('1${bits.map((v) => v ? 1 : 0).join()}', radix: 2).toRadixString(16);

String encodeRhythm(String name, Meter m, List<bool> a, List<bool> b, int bpm, String? sound, String? soundB) => [
      'RITMO', m.num, m.den, m.div, m.groups.join(), _hex(a), _hex(b), bpm,
      max(0, drumSounds.indexOf(sound ?? 'clave')), max(0, drumSounds.indexOf(soundB ?? 'snare')),
      Uri.encodeComponent(cleanRhythmName(name)).replaceAll('-', '%2D'),
    ].join('-');

final _code = RegExp(r'RITMO-(\d{1,2})-(4|8|16)-([1-4])-([1-9]{1,16})-([0-9a-f]{1,9})-([0-9a-f]{1,9})-(\d{2,3})-([0-6])-([0-6])-([^\s-]{1,400})');

/// Controlla tutto: il codice può arrivare da chiunque.
RhythmDef? decodeRhythm(String? text) {
  final m = _code.firstMatch(text ?? '');
  if (m == null) return null;
  final num = int.parse(m[1]!), den = m[2]!, div = int.parse(m[3]!), n = num * div;
  final groups = [for (final c in m[4]!.split('')) int.parse(c)];
  if (num < 2 || num > 16 || n > 32 || groups.reduce((x, y) => x + y) != num) return null;
  String? bits(String hex) {
    final b = int.parse(hex, radix: 16).toRadixString(2);
    return b.length == n + 1 ? b.substring(1).replaceAll('0', '.').replaceAll('1', 'x') : null;
  }

  final a = bits(m[5]!), b = bits(m[6]!);
  if (a == null || b == null) return null;
  var name = '';
  try {
    name = Uri.decodeComponent(m[10]!);
  } catch (_) {}
  return RhythmDef(
      id: 'mine:${[for (var i = 1; i < 7; i++) m[i]].join('-')}', sig: '$num/$den', groups: groups, a: a, b: b,
      sound: drumSounds[int.parse(m[8]!)], soundB: drumSounds[int.parse(m[9]!)], group: 'mine', name: cleanRhythmName(name),
      bpm: int.parse(m[7]!).clamp(40, 180), code: m[0], info: 'Un ritmo salvato da te.');
}

/// Ritmi salvati dall'utente e ritmi superati in «Suona a Tempo».
class RhythmStore {
  static List<RhythmDef> mine = [];
  static Map<String, List<String>> passed = {'easy': [], 'medium': [], 'hard': []};

  static void load() {
    setMine(Store.read('studioRhythms_v1'));
    setPassed(Store.read('studioTap_v1'));
  }

  static void setMine(Object? codes) {
    mine = [];
    for (final c in (codes is List ? codes : const []).take(60)) {
      final r = c is String ? decodeRhythm(c) : null;
      if (r != null && !mine.any((x) => x.id == r.id)) mine.add(r);
    }
  }

  static void setPassed(Object? v) => passed = {
        for (final k in ['easy', 'medium', 'hard'])
          k: [
            if (v is Map && v[k] is List)
              for (final x in (v[k] as List).take(500))
                if (x is String && x.length < 60) x,
          ],
      };

  static void add(RhythmDef r) {
    mine = [r, ...mine.where((x) => x.id != r.id)].take(60).toList();
    save();
  }

  static void remove(RhythmDef r) {
    mine = mine.where((x) => x.id != r.id).toList();
    save();
  }

  static void save() {
    Store.write('studioRhythms_v1', [for (final r in mine) r.code]);
    Store.write('studioTap_v1', passed);
  }
}
