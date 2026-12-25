import 'dart:math';

import 'music.dart';
import 'util.dart';

/// Un suono da pianificare: nota (anche fuori intonazione) oppure colpo secco.
class Sound {
  const Sound(this.at, double this.midi, this.dur) : accent = false;
  const Sound.click(this.at, this.accent) : midi = null, dur = 0;
  final double at, dur;
  final double? midi;
  final bool accent;
}

List<Sound> chordSounds(List<int> notes, double stagger, double dur) => [for (final (i, m) in notes.indexed) Sound(i * stagger, m.toDouble(), dur)];

/// Chi usa l'app e che strumento suona: da qui nascono esercizi mirati e programma del giorno.
class Player {
  const Player(this.id);
  factory Player.load() {
    final id = Store.map(_key)['player'];
    return Player((data['players'] as Map).containsKey(id) ? id as String : null);
  }
  static const _key = 'studioPlayer_v1';
  final String? id;
  Json? get _p => id == null ? null : data['players'][id];
  void save() => Store.write(_key, {'player': id});

  String get family => id == null ? 'any' : instruments[id]?.family ?? id!;
  List<String> get gens => id == null ? const ['tuneCheck', 'leap', 'inversion', 'rootMove', 'subdiv', 'tempo'] : [for (final g in _p!['gens']) g as String];
  Map<String, num> get weights => {...(data['baseWeights'] as Map).cast<String, num>(), ...((_p?['w'] ?? {}) as Map).cast<String, num>()};
  String topicId(String gen) => '$gen-${id ?? 'any'}';
  String get name => id == null ? 'Programma generale' : _p!['name'] ?? instruments[id]!.name;

  /// Timbro con cui suonano gli esercizi (voce e batteria usano il pianoforte).
  String? get sound => id == null ? null : _p!['sound'] ?? id;
}

class Choice {
  const Choice(this.label, {this.sub, this.play});
  final String label;
  final String? sub;
  final List<Sound>? play;
}

class Question {
  const Question({required this.text, required this.play, required this.choices, required this.answer, required this.explain, required this.sound, this.silent = false, this.neck});
  final String text, explain, sound;
  final List<Sound> play;
  final List<Choice> choices;
  final int answer;

  /// Non suona da sola: il suono svelerebbe la risposta.
  final bool silent;

  /// Punto acceso sul manico in miniatura.
  final ({List<int> open, bool bowed, int string, int fret})? neck;
}

/// Inventa una domanda. L'ordine delle estrazioni casuali è quello del sito.
Question makeQuestion(String gen, Player player, String instrument, String difficulty) {
  final inst = player.id ?? instrument, sound = player.sound ?? (instruments.containsKey(inst) ? inst : 'piano');
  final open = player.id == null ? const <int>[] : Strings.open(inst), bowed = instruments[sound]!.family == 'bowed';
  final level = const {'easy': 0, 'medium': 1, 'hard': 2}[difficulty]!, base = 12 * (max(2, instruments[sound]!.defaultOctave) + 1);
  List<Sound> one(num midi, double dur) => [Sound(0, midi.toDouble(), dur)];

  switch (gen) {
    case 'openString':
      final i = randInt(open.length), n = open.length;
      return Question(
          sound: sound, text: 'Quale corda a vuoto sta suonando?', play: one(open[i], level == 2 ? 0.7 : 2),
          choices: [for (final (k, m) in open.indexed) Choice(midiName(m), sub: '${n - k}ª corda', play: one(m, 1.6))].reversed.toList(),
          answer: n - 1 - i, explain: 'Era la <strong>${n - i}ª corda</strong>: ${midiName(open[i])}.');
    case 'fret':
      final last = bowed ? 7 : const [5, 12, 12][level];
      int s, f, m;
      do {
        s = randInt(open.length);
        f = 1 + randInt(last);
        m = open[s] + f;
      } while (level < 2 && isBlack(m));
      final near = shuffled([for (final d in [-3, -2, -1, 1, 2, 3, 4, 5]) if (level == 2 || !isBlack(m + d)) m + d]).take(3);
      final all = [m, ...near]..sort();
      return Question(
          sound: sound, text: 'Che nota è il punto acceso?', silent: true, neck: (open: open, bowed: bowed, string: s, fret: f), play: one(m, 1.8),
          choices: [for (final x in all) Choice(pcName(x), play: one(x, 1.2))], answer: all.indexOf(m),
          explain: bowed
              ? 'Corda ${pcName(open[s])}, $f ${f == 1 ? 'semitono' : 'semitoni'} sopra la corda vuota: <strong>${pcName(m)}</strong>.'
              : 'Corda ${pcName(open[s])}, tasto $f: <strong>${pcName(m)}</strong>.');
    case 'tuneCheck':
      final m = open.isNotEmpty ? pickOne(open) : base + pickOne<int>([0, 2, 4, 5, 7, 9]);
      final dir = pickOne([-1, 0, 1]), cents = dir * (const [42, 26, 14][level] + randInt(6));
      return Question(
          sound: sound, text: 'La seconda nota, rispetto alla prima, com\'è?', play: [Sound(0, m.toDouble(), 1.1), Sound(1.15, m + cents / 100, 1.5)],
          choices: const [Choice('Calante', sub: 'troppo bassa'), Choice('Uguale', sub: 'intonata'), Choice('Crescente', sub: 'troppo alta')], answer: dir + 1,
          explain: dir != 0 ? 'La seconda era <strong>${cents.abs()} cent</strong> ${dir < 0 ? 'più bassa' : 'più alta'}.' : 'Erano <strong>identiche</strong>.');
    case 'inversion':
      final root = base + pickOne<int>([0, 2, 4, 5, 7, 9]), third = pickOne<int>([3, 4]), k = randInt(3);
      final forms = [for (final f in [[0, third, 7], [third, 7, 12], [7, 12, 12 + third]]) [for (final x in f) root + x]];
      List<Sound> say(List<int> f) => chordSounds(f, const [0.3, 0.12, 0.02][level], 2);
      return Question(
          sound: sound, text: 'Accordo di <strong>${pcName(root)} ${third == 4 ? 'maggiore' : 'minore'}</strong>: quale nota sta al basso?', play: say(forms[k]),
          choices: [for (final (i, (label, x)) in [('Stato fondamentale', 0), ('Primo rivolto', third), ('Secondo rivolto', 7)].indexed) Choice(label, sub: 'al basso ${pcName(root + x)}', play: say(forms[i]))],
          answer: k, explain: 'Al basso c\'era <strong>${pcName(forms[k][0])}</strong>: ${forms[k].map(pcName).join(' – ')}.');
    case 'rootMove':
      final moves = [('I → IV', 5), ('I → V', 7), ('I → vi', 9), ('I → ii', 2), ('I → ♭VII', 10)].take(3 + level).toList();
      final k = randInt(moves.length), low = max(28, base > 48 ? base - 12 : base) + randInt(6);
      List<Sound> say(int d) {
        final to = d > 6 ? low + d - 12 : low + d, up = to < 28 ? to + 12 : to;
        return [for (final (i, m) in [low, low, up, up].indexed) Sound(i * 0.48, m.toDouble(), 0.6)];
      }

      return Question(
          sound: sound, text: 'Il basso parte da <strong>${pcName(low)}</strong> (I grado). Dove arriva?', play: say(moves[k].$2),
          choices: [for (final (label, d) in moves) Choice(label, sub: pcName(low + d), play: say(d))], answer: k,
          explain: 'Era <strong>${moves[k].$1}</strong>: da ${pcName(low)} a ${pcName(low + moves[k].$2)}.');
    case 'leap':
      final set = [(12, 'P8'), (7, 'P5'), (5, 'P4'), (4, 'M3'), (3, 'm3')].take(3 + level).toList();
      final k = randInt(set.length), down = level > 0 && random() < 0.4, m = base + randInt(7);
      String name(String id) => intervalTypes.firstWhere((t) => t.id == id).name;
      List<Sound> say(int d) => [Sound(0, (down ? m + d : m).toDouble(), 0.9), Sound(0.62, (down ? m : m + d).toDouble(), 1.5)];
      return Question(
          sound: sound, text: down ? 'Di quanto scende la melodia?' : 'Di quanto sale la melodia?', play: say(set[k].$1),
          choices: [for (final (d, id) in set) Choice(name(id), play: say(d))], answer: k,
          explain: '<strong>${name(set[k].$2)}</strong>: da ${midiName(down ? m + set[k].$1 : m)} a ${midiName(down ? m : m + set[k].$1)}.');
    case 'transpose':
      final meta = instruments[inst]!, written = 60 + pickOne<int>(level == 2 ? [for (var i = 0; i < 12; i++) i] : majorOffsets), real = written - meta.reads;
      final all = [real, ...shuffled([for (final d in [-2, -1, 1, 2, 3, 5]) real + d]).take(3)]..sort();
      return Question(
          sound: sound, text: 'Sullo spartito leggi <strong>${pcName(written)}</strong>. Che nota reale esce?', silent: true, play: one(real, 1.6),
          choices: [for (final x in all) Choice(pcName(x), play: one(x, 1.2))], answer: all.indexOf(real),
          explain: 'Strumento in ${noteNames[notation]![meta.key]}: suona <strong>${meta.reads} semitoni sotto</strong> la nota scritta. ${pcName(written)} diventa <strong>${pcName(real)}</strong>.');
    case 'subdiv':
      final set = [(2, 'Ottavi'), (3, 'Terzine'), (4, 'Sedicesimi'), (6, 'Sestine'), (5, 'Quintine')].take(3 + level).toList()..sort((a, b) => a.$1 - b.$1);
      final k = randInt(set.length), beat = const [0.85, 0.75, 0.68][level];
      List<Sound> say(int n) => [for (var b = 0; b < 4; b++) for (var i = 0; i < n; i++) Sound.click(0.05 + (b + i / n) * beat, i == 0)];
      return Question(
          sound: sound, text: 'In quante parti è diviso ogni battito?', play: say(set[k].$1), choices: [for (final (n, name) in set) Choice('$n', sub: name, play: say(n))],
          answer: k, explain: '<strong>${set[k].$1}</strong> colpi per battito.');
    case 'tempo':
      final set = const [[60, 90, 120, 160], [60, 80, 100, 120, 140], [70, 80, 90, 100, 110, 120]][level], k = randInt(set.length);
      List<Sound> say(int bpm) => [for (var i = 0; i < 8; i++) Sound.click(0.05 + (i * 60) / bpm, i % 4 == 0)];
      return Question(
          sound: sound, text: 'A che velocità va questo battito?', play: say(set[k]), choices: [for (final b in set) Choice('$b BPM', play: say(b))], answer: k,
          explain: 'Erano <strong>${set[k]} BPM</strong>.');
  }
  throw ArgumentError(gen);
}
