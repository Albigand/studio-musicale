import 'dart:math';

import '../core/music.dart' show Json;

const lessonLanguages = ['en', 'it', 'fr', 'de', 'es', 'pt'];

/// Una lezione: titolo, scene, tempi della voce (tutto dai dati del sito).
class Lesson {
  Lesson(Json j, Json times)
      : id = j['id'], category = j['cat'], go = j['go'], _title = (j['title'] as List).cast(), flow = j['flow'] == 1 || j['flow'] == true, //
        scenes = [for (final s in j['scenes']) s as Json], _times = times;
  final String id, category, go;
  final List<String> _title;
  final bool flow;
  final List<Json> scenes;
  final Json _times;

  String title(String lang) => _title[lessonLanguages.indexOf(lang)];
  double duration(String lang) => (_times[lang]['d'] as num).toDouble();
  double start(String lang, int i) => (_times[lang]['s'][i][0] as num).toDouble();
  Json times(String lang) => _times[lang];
  String say(String lang, int i) => (scenes[i]['say'][lessonLanguages.indexOf(lang)] as String).replaceAll('*', '');
}

class Cue {
  const Cue(this.at, this.d, this.n, this.k);
  final double at, d;
  final List<int>? n;
  final int? k;
}

double clamp01(double x) => x.clamp(0.0, 1.0);

/// Tutto ciò che serve a disegnare un istante: scena, tempi, note che stanno suonando.
class Scene {
  Scene._(this.lesson, this.lang, this.i, this.start, this.end, this.voice, this.marks, this.cues, this.T);
  final Lesson lesson;
  final String lang;
  final int i;

  /// Inizio della scena, durata, inizio dei suoni (fine della voce), inizio e fine di ogni frase.
  final double start, end, voice;
  final List<double> marks;
  List<Cue> cues;

  /// Secondi dall'inizio: del video ([T]), della scena ([t]), dalla fine della voce ([e], negativi mentre parla).
  double T;
  late double t = T - start, e = T - voice;

  /// 0→1 mentre la voce parla ([r]) e lungo la scena ([p]); quanto sta suonando qualcosa ([any]); colpetto a ogni suono ([kick]).
  late double r = clamp01((T - marks.first) / (marks.last - marks.first)), p = clamp01(t / end), any = _best((_) => true), first = _since((_) => true);
  late double kick = 5.2 * first * exp(1 - 14 * first) * min(1, end / max(1, cues.length) / 0.5);

  /// Copertine: note accese a mano.
  bool allOn = false;

  static Scene at(Lesson l, String lang, double T) {
    final tm = l.times(lang), list = tm['s'] as List, n = list.length;
    double d(Object? v) => (v as num).toDouble();
    var i = n - 1;
    while (i > 0 && T < d(list[i][0])) {
      i--;
    }
    final a = d(list[i][0]), m = d(list[i][1]), end = i + 1 < n ? d(list[i + 1][0]) : d(tm['d']);
    return Scene._(l, lang, i, a, end - a, m, [for (final x in list[i][2]) d(x)], [
      for (final c in l.scenes[i]['cues'])
        Cue(c['p'] == 1 ? d(c['t']) : m - a + d(c['t']), d(c['d']), (c['n'] as List?)?.isNotEmpty == true ? [for (final x in c['n']) x as int] : null, c['k'] as int?),
    ], T);
  }

  String get draw => lesson.scenes[i]['draw'];
  Json get a => lesson.scenes[i]['a'];
  Json? get prev => i > 0 ? lesson.scenes[i - 1]['a'] : null;
  bool _still = false;

  /// La scena prima usava lo stesso disegno: la base è già in vista e non deve ricomparire.
  bool get same => !_still && i > 0 && lesson.scenes[i - 1]['draw'] == draw;

  /// Istante fermo per le copertine: tutto comparso, niente in movimento.
  void freeze() {
    t = T = 40.4;
    r = 1;
    p = 0.9;
    any = 0.8;
    kick = 0;
    first = 99;
    _still = true;
    if (draw == 'keys' && a['lit'] == null) allOn = true;
    if (draw == 'path') cues = const [];
  }

  double _level(Cue c) => t >= c.at && t < c.at + c.d ? 1 - pow((t - c.at) / c.d, 2).toDouble() : 0;
  double _best(bool Function(Cue) f) => cues.fold(0, (x, c) => f(c) ? max(x, _level(c)) : x);
  double _since(bool Function(Cue) f) => cues.fold(99, (x, c) => t >= c.at && f(c) ? min(x, t - c.at) : x);
  Cue? cue(int i) => i < cues.length ? cues[i] : null;
  bool _has(Cue c, int note) => c.n != null && c.n!.contains(note);
  double on(int note) => allOn ? (cues.any((c) => _has(c, note)) ? 1 : 0) : _best((c) => _has(c, note));
  double onPc(int pc) => _best((c) => c.n != null && c.n!.any((x) => x % 12 == pc));
  double since(int note) => _since((c) => _has(c, note));
  double sincePc(int pc) => _since((c) => c.n != null && c.n!.any((x) => x % 12 == pc));

  // ignore: non_constant_identifier_names
  String L(Object? x) => '${x is List ? x[lessonLanguages.indexOf(lang)] : x}';
  String number(String x) => lang == 'en' ? x : x.replaceAll('.', ',');
  String note(int x, [String? acc]) => acc == '♯' || acc == '♭' ? _names[lang == 'de' ? 'en' : lang]![(x + (acc == '♯' ? 11 : 1)) % 12] + acc! : _names[lang]![x % 12];
  static const _names = {
    'en': ['C', 'C♯', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'],
    'de': ['C', 'Cis', 'D', 'Es', 'E', 'F', 'Fis', 'G', 'As', 'A', 'B', 'H'],
    'it': ['Do', 'Do♯', 'Re', 'Mi♭', 'Mi', 'Fa', 'Fa♯', 'Sol', 'La♭', 'La', 'Si♭', 'Si'],
    'fr': ['Do', 'Do♯', 'Ré', 'Mi♭', 'Mi', 'Fa', 'Fa♯', 'Sol', 'La♭', 'La', 'Si♭', 'Si'],
    'es': ['Do', 'Do♯', 'Re', 'Mi♭', 'Mi', 'Fa', 'Fa♯', 'Sol', 'La♭', 'La', 'Si♭', 'Si'],
    'pt': ['Dó', 'Dó♯', 'Ré', 'Mi♭', 'Mi', 'Fá', 'Fá♯', 'Sol', 'Lá♭', 'Lá', 'Si♭', 'Si'],
  };
}

/// Le frasi del sottotitolo, divise come le ha lette la voce.
List<String> sayParts(String text) => text.split(RegExp(r'(?<=[.!?…]) (?=\S{2,}|\S+\s\S)')).fold(<String>[], (l, s) {
      if (l.isNotEmpty && (s.length < 16 || l.last.length < 16)) {
        l.last = '${l.last} $s';
      } else {
        l.add(s);
      }
      return l;
    });
