import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'music.dart';
import 'players.dart';
import 'rhythm.dart';
import 'util.dart';

/// Argomento di una risposta: area, id e nome (il nome salvato resta in italiano).
typedef Topic = (String area, String id, String name);

/// Punteggio, serie e precisione.
class Stats extends ChangeNotifier {
  static const _key = 'pianoEarTrainerStats_v1';
  int score = 0, streak = 0, bestStreak = 0, totalQuestions = 0, firstTryCorrect = 0;

  void load() => restore(Store.map(_key));

  void answer(bool ok, int points, bool firstTry) {
    if (firstTry) {
      totalQuestions++;
      if (ok) {
        firstTryCorrect++;
        score += points + streak * 2;
        streak++;
        bestStreak = max(bestStreak, streak);
      } else {
        streak = 0;
      }
    } else if (ok) {
      score += 5;
    }
    _save();
  }

  Json toJson() => {'score': score, 'streak': streak, 'bestStreak': bestStreak, 'totalQuestions': totalQuestions, 'firstTryCorrect': firstTryCorrect};
  void restore(Object? raw) {
    int n(String k) {
      final v = raw is Map ? raw[k] : null;
      return v is num && v.isFinite && v >= 0 ? min(v, 1e9).floor() : 0;
    }

    score = n('score');
    streak = n('streak');
    bestStreak = n('bestStreak');
    totalQuestions = n('totalQuestions');
    firstTryCorrect = n('firstTryCorrect');
    _save();
  }

  void _save() {
    Store.write(_key, toJson());
    notifyListeners();
  }

  String get accuracy => totalQuestions == 0 ? '—' : '${jsRound(firstTryCorrect / totalQuestions * 100)}%';
}

class TopicStat {
  TopicStat(this.area, this.id, this.name, this.ok, this.tot, this.last);
  final String area, id, name, last;
  final int ok, tot;
  double get now => _ratio(last);
}

double _ratio(String s) => s.isEmpty ? 0 : '1'.allMatches(s).length / s.length;

/// Risposte per argomento e per giorno, solo sul dispositivo.
class Progress extends ChangeNotifier {
  static const _key = 'studioProgress_v1';
  Map<String, List<int>> days = {}, daily = {};
  Map<String, Json> _topics = {};

  /// Durante l'allenamento del giorno escono più spesso le cose che si sbagliano.
  bool weighted = false;

  void load() => restore(Store.read(_key));
  Json toJson() => {'days': days, 'topics': _topics, 'daily': daily};

  /// I dati possono arrivare anche da un salvataggio incollato: si tiene solo ciò che ha la forma giusta.
  void restore(Object? raw) {
    int n(Object? v) => v is num && v.isFinite && v >= 0 ? min(v, 1e9).floor() : 0;
    Map part(String k) => raw is Map && raw[k] is Map ? raw[k] as Map : const {};
    Map<String, List<int>> dates(String k) => {
          for (final MapEntry(key: d, value: v) in part(k).entries.take(5000))
            if (v is List && RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch('$d'))
              '$d': () {
                final tot = v.length > 1 ? n(v[1]) : 0;
                return [min(v.isEmpty ? 0 : n(v[0]), tot), tot];
              }(),
        };
    days = dates('days');
    daily = dates('daily');
    String cut(Object? v, int len) {
      final s = v is String ? v : '';
      return s.length > len ? s.substring(0, len) : s;
    }

    _topics = {
      for (final MapEntry(key: k, value: v) in part('topics').entries.take(2000))
        if (v is Map && '$k'.contains('|') && (data['areas'] as Map).containsKey('$k'.split('|').first) && '$k'.length <= 60)
          '$k': () {
            final tot = n(v['tot']), last = cut(v['last'], 60).replaceAll(RegExp('[^01]'), '');
            return <String, dynamic>{'name': cut(v['name'], 60), 'ok': min(n(v['ok']), tot), 'tot': tot, 'last': last.substring(max(0, last.length - 12))};
          }(),
    };
    save();
  }

  void save() {
    Store.write(_key, toJson());
    notifyListeners();
  }

  void log(Topic topic, bool ok) {
    final (area, id, name) = topic;
    final d = days.putIfAbsent(dayKey(), () => [0, 0]);
    d[1]++;
    if (ok) d[0]++;
    final t = _topics.putIfAbsent('$area|$id', () => {'name': '', 'ok': 0, 'tot': 0, 'last': ''});
    t['name'] = name;
    t['tot']++;
    if (ok) t['ok']++;
    final last = '${t['last']}${ok ? 1 : 0}';
    t['last'] = last.substring(max(0, last.length - 12));
    final old = days.keys.toList()..sort();
    old.take(max(0, old.length - 400)).forEach(days.remove);
    save();
  }

  List<TopicStat> topics([String? area]) => [
        for (final MapEntry(key: k, value: t) in _topics.entries)
          if (area == null || k.startsWith('$area|')) TopicStat(k.substring(0, k.indexOf('|')), k.substring(k.indexOf('|') + 1), t['name'], t['ok'], t['tot'], t['last']),
      ];

  ({int tot, int ok, double now}) area(String a) {
    final l = topics(a);
    return (tot: l.fold(0, (s, t) => s + t.tot), ok: l.fold(0, (s, t) => s + t.ok), now: _ratio(l.map((t) => t.last).join()));
  }

  /// Argomenti da ripassare: almeno tre risposte e meno del 70% nelle ultime.
  List<TopicStat> weak() => stableSorted(topics().where((t) => t.last.length >= 3 && t.now < 0.7), (a, b) => a.now.compareTo(b.now));

  T pick<T>(List<T> list, String area, Object Function(T) idOf) {
    if (!weighted) return pickOne(list);
    final w = [
      for (final x in list)
        () {
          final t = _topics['$area|${idOf(x)}'];
          return t == null ? 1.5 : 0.5 + 3 * (1 - _ratio(t['last']));
        }(),
    ];
    var r = random() * w.fold(0.0, (s, v) => s + v);
    for (var i = 0; i < list.length; i++) {
      if ((r -= w[i]) < 0) return list[i];
    }
    return list.last;
  }
}

// ---------------------------------------------------------------- salvataggio da copiare, compatibile con il sito

String exportCode(Progress p, Stats s) {
  final all = {'p': p.toJson(), 's': s.toJson(), 't': RhythmStore.passed, 'r': [for (final r in RhythmStore.mine) r.code]};
  return 'STUDIO1:${base64.encode(utf8.encode(jsonEncode(all)))}';
}

bool importCode(String text, Progress p, Stats s) {
  if (text.length > 1000000) return false;
  final m = RegExp('STUDIO1:([A-Za-z0-9+/=]+)').firstMatch(text.replaceAll(RegExp(r'\s+'), ''));
  if (m == null) return false;
  Object? all;
  try {
    final b = m[1]!.replaceAll('=', '');
    all = jsonDecode(utf8.decode(base64.decode(b.padRight((b.length + 3) ~/ 4 * 4, '='))));
  } catch (_) {
    return false;
  }
  if (all is! Map || all['p'] is! Map || all['s'] is! Map) return false; // vuoto: cancellerebbe tutto dicendo «ripristinato»
  p.restore(all['p']);
  s.restore(all['s']);
  RhythmStore.setPassed(all['t']);
  RhythmStore.setMine(all['r']);
  RhythmStore.save();
  return true;
}

// ---------------------------------------------------------------- programma del giorno

class DailyBlock {
  const DailyBlock({required this.id, required this.group, required this.area, required this.mode, required this.icon, required this.title, required this.n, required this.sec, this.gen});
  final String id, group, area, mode, icon, title;
  final int n, sec;
  final String? gen;
}

final List<DailyBlock> dailyBlocks = [
  for (final j in data['dailyBlocks'])
    DailyBlock(id: j['id'], group: j['group'], area: j['area'], mode: j['mode'], icon: j['icon'], title: j['title'], n: j['n'], sec: j['sec']),
];

DailyBlock? blockOf(String id, Player player) {
  if (!id.startsWith('mine:')) return dailyBlocks.where((b) => b.id == id).firstOrNull;
  final g = id.substring(5), info = data['generators'][g];
  if (info == null || !player.gens.contains(g)) return null;
  return DailyBlock(id: id, group: 'mine', area: 'mine', gen: g, mode: 'mine', icon: info['icon'], title: info['title'], n: info['n'], sec: info['sec']);
}

/// Numeri "casuali" ma uguali per tutto il giorno: il programma non cambia se si riapre l'app.
double Function() seeded(String text) {
  int imul(int a, int b) => (a * b) & 0xFFFFFFFF;
  var h = 2166136261;
  for (final c in text.codeUnits) {
    h = imul(h ^ c, 16777619);
  }
  return () {
    h = imul(h ^ (h >> 15), 2246822507);
    h = imul(h ^ (h >> 13), 3266489909);
    h ^= h >> 16;
    return h / 4294967296;
  };
}

List<String> makePlan(String day, bool voice, Player player, Progress progress) {
  final rnd = seeded('$day${player.id ?? ''}'), w = player.weights;
  List<DailyBlock> rank(String group) {
    final scored = [
      for (final b in dailyBlocks)
        if (b.group == group)
          () {
            final s = progress.area(b.area), need = s.tot < 6 ? 0.45 : 1 - s.now;
            return (b, (need * 1.3 + rnd()) * (w[b.id] ?? 1));
          }(),
    ];
    return [for (final x in stableSorted(scored, (x, y) => y.$2.compareTo(x.$2))) x.$1];
  }

  final beat = rank('beat'), voices = rank('voice'), ear = <DailyBlock>[]; // stesso ordine di chiamate del sito
  for (final b in rank('ear')) {
    if (!ear.any((e) => e.area == b.area)) ear.add(b);
  }
  final mine = stableSorted([
    for (final g in player.gens)
      () {
        final t = progress.topics('mine').where((x) => x.id == player.topicId(g)).firstOrNull;
        return ('mine:$g', (t != null && t.last.length >= 3 ? 1 - t.now : 0.45) * 1.3 + rnd());
      }(),
  ], (x, y) => y.$2.compareTo(x.$2));
  final queue = {'beat': [for (final b in beat) b.id], 'ear': [for (final b in ear) b.id], 'voice': [for (final b in voices) b.id], 'mine': [for (final m in mine) m.$1]};
  final slots = [for (final s in data['slots'][player.family]) s as String];
  if (voice) slots[4] = 'voice';
  if (voice && player.family == 'voice') slots[2] = 'voice'; // chi canta, canta di più
  return [for (final k in slots) queue[k]!.removeAt(0)];
}

String levelFor(DailyBlock b, Player player, Progress progress) {
  var (:tot, ok: _, :now) = progress.area(b.area);
  if (b.gen != null) {
    final t = progress.topics('mine').where((x) => x.id == player.topicId(b.gen!)).firstOrNull;
    tot = t == null ? 0 : t.tot * 2;
    now = t?.now ?? 0;
  }
  return tot >= 40 && now >= 0.85 ? 'hard' : tot >= 15 && now >= 0.8 ? 'medium' : 'easy';
}

int dailyStreak(Progress p) {
  var d = dayKey(), n = 0;
  if (!p.daily.containsKey(d)) d = addDays(d, -1);
  while (p.daily.containsKey(d)) {
    n++;
    d = addDays(d, -1);
  }
  return n;
}
