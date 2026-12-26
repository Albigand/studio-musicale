import 'dart:math';

import 'package:flutter/painting.dart';

import '../core/music.dart' show Json;
import 'draw.dart';
import 'pen.dart';
import 'scene.dart';

/// Disegni che sanno passare da soli da una scena all'altra.
const _own = {'keys', 'neck', 'cochlea'};

/// La scena con una cinepresa leggera: respira piano e sobbalza appena sui suoni.
void _shot(Pen c, Scene s, double zoom, bool still) {
  final z = still ? 1.0 : zoom * (1.004 + 0.012 * sin(s.T * 0.4) + 0.008 * s.kick);
  c
    ..save()
    ..translate(cx, cy)
    ..scale(z, z)
    ..translate(-cx, -cy);
  drawings[s.draw]!(c, s, s.a);
  c.restore();
}

int _size(Json? a) => ((a?['v'] ?? a?['st']) as List?)?.length ?? -1;

/// Un fotogramma completo del video, come nel sito. [still]: per chi ha chiesto al telefono meno movimento.
void drawFrame(Canvas canvas, Lesson l, String lang, double time, {bool captions = true, bool still = false}) {
  final c = Pen(canvas), s = Scene.at(l, lang, time), n = l.scenes.length, move = s.i > 0 && !l.flow ? s.t / 0.5 : 1.0;
  canvas.drawRect(const Rect.fromLTWH(0, 0, sheetW, sheetH), Paint()..color = vBg);
  if (!still) drawAir(c, s);
  final now = _size(s.a), before = _size(s.prev);
  if (move >= 1 || (s.same && (_own.contains(s.draw) || (now < 0 ? 1 : now) == (before < 0 ? 0 : before)))) {
    _shot(c, s, 1, still);
  } else {
    // stesso disegno = si trasforma sul posto; disegno nuovo = quello vecchio si avvicina e svanisce, il nuovo arriva da dietro
    final old = Scene.at(l, lang, time - s.t - 0.02);
    String? pattern(Json? a) => (a?['rows'] as List?)?.first['p'] as String?;
    final g = pattern(s.a), soft = s.same && !(g != null && g.length != pattern(s.prev)?.length);
    void on(Scene x, double zoom, double alpha, BlendMode mode) => alpha <= 0.01 ? null : c.layer(min(1, alpha), mode, () => _shot(c, x, zoom, still));
    // i valori già calcolati restano fermi, scorre solo l'orologio generale
    old
      ..t = old.t
      ..e = old.e
      ..r = old.r
      ..p = old.p
      ..any = old.any
      ..first = old.first
      ..kick = old.kick
      ..T = time;
    on(old, soft ? 1 : 1 + 0.2 * ease(move * 1.6), 1 - ease(soft ? move : move * 1.9), BlendMode.srcOver);
    on(s, soft ? 1 : 0.86 + 0.14 * easeOut(move * 1.4 - 0.4), ease(soft ? move : move * 1.5 - 0.5), BlendMode.plus);
  }
  final seg = (sheetW - 160 - (n - 1) * 12) / n; // una tacca per scena, come nelle storie
  for (var i = 0; i < n; i++) {
    final x = 80 + i * (seg + 12), k = i < s.i ? 1.0 : i > s.i ? 0.0 : clamp01(s.t / s.end);
    box(c, x, 84, seg, 8, 4, rgba(255, 255, 255, .16));
    if (k > 0) box(c, x, 84, max(8, seg * k), 8, 4, vAmber);
  }
  final kick = l.title(lang).toUpperCase();
  c.text(kick, 540, 168, _fit(kick, 700, 36, 920, 5), color: const Color(0xFF9CA3AF), w: 700, spacing: 5);
  _heading(c, s);
  if (captions) _caption(c, s);
}

double _fit(String t, int weight, double px, double width, [double spacing = 0]) {
  while (px > 26 && Pen.measure(t, px, weight, spacing) > width) {
    px -= 2;
  }
  return px;
}

/// Titoletto: le parole salgono una dopo l'altra.
void _heading(Pen c, Scene s) {
  final head = s.L(s.lesson.scenes[s.i]['h']), px = _fit(head, 900, 92, 960), space = Pen.measure(' ', px, 900);
  var x = 540 - Pen.measure(head, px, 900) / 2;
  for (final (i, w) in head.split(' ').indexed) {
    final k = s.i > 0 ? easeOut((s.t - i * 0.07) / 0.4) : 1.0, wide = Pen.measure(w, px, 900);
    c
      ..alpha = (k * 10).round() / 10 // a gradini, come i sottotitoli: le scritte preparate si riusano
      ..text(w, x + wide / 2, 262 + 46 * (1 - k), px, w: 900);
    x += wide + space;
  }
  c.alpha = 1;
}

typedef _Word = ({String t, bool key, int at});

void _caption(Pen c, Scene s) {
  final parts = sayParts(s.L(s.lesson.scenes[s.i]['say']));
  var k = 0;
  while (k < parts.length - 1 && s.T >= s.marks[(k + 1) * 2] - 0.05) {
    k++;
  }
  final from = s.marks[k * 2], to = s.marks[k * 2 + 1], words = <_Word>[];
  var star = false, count = 0;
  for (final t in parts[k].split(' ')) {
    if (t.isEmpty) continue;
    final key = star || t.contains('*');
    if ('*'.allMatches(t).length.isOdd) star = !star;
    final plain = t.replaceAll('*', '');
    words.add((t: plain, key: key, at: count));
    count += plain.length + 1;
  }
  List<List<_Word>> wrap(double px, double width) {
    final space = Pen.measure(' ', px, 700), lines = [<_Word>[]];
    var w = 0.0;
    for (final o in words) {
      final ow = Pen.measure(o.t, px, 700);
      if (w > 0 && w + space + ow > width) {
        lines.add([]);
        w = 0;
      }
      lines.last.add(o);
      w += (w > 0 ? space : 0) + ow;
    }
    return lines;
  }

  var lines = wrap(54, 900), px = 54.0;
  if (lines.length > 4) {
    px = 46;
    lines = wrap(px, 920);
  }
  final space = Pen.measure(' ', px, 700);
  for (final (y, line) in lines.indexed) {
    var x = 540 - (line.fold(0.0, (w, o) => w + Pen.measure(o.t, px, 700)) + space * (line.length - 1)) / 2;
    for (final o in line) {
      // dieci gradini di trasparenza bastano, e le scritte già preparate si riusano
      final near = (clamp01((s.T - (from + ((to - from) * o.at) / count)) / 0.12) * 10).round() / 10;
      c
        ..alpha = 0.28 + 0.72 * near
        ..text(o.t, x, 1500 + (y - (lines.length - 1) / 2) * px * 1.32, px, color: o.key ? vAmber : vInk, w: 700, align: TextAlign.left);
      x += Pen.measure(o.t, px, 700) + space;
    }
  }
  c.alpha = 1;
}

/// Scena mostrata come copertina nell'elenco.
const _cover = {
  'note': 2, 'octave': 4, 'harmonics': 1, 'timbre': 4, 'beats': 0, 'twelve': 5, 'temperament': 1, 'majorscale': 2, 'modes': 5, 'pentatonic': 1, 'consonance': 4, 'majorminor': 0, 'chord': 4, 'fourchords': 0, 'tension': 5, //
  'fifths': 5, 'tritone': 1, 'tempo': 3, 'meter': 2, 'polyrhythm': 0, 'swing': 2, 'clave': 1, 'speed': 5, 'ear': 2, 'missing': 1, 'relative': 5, 'chills': 3, 'practice': 0, 'staff': 5, 'frets': 1,
};

/// Copertina quadrata su un foglio 1000×1000.
void drawCover(Canvas canvas, Lesson l, String lang) {
  canvas
    ..drawRect(const Rect.fromLTWH(0, 0, 1000, 1000), Paint()..color = vBg)
    ..translate(-40, -350);
  final i = _cover[l.id] ?? 0, s = Scene.at(l, lang, (l.times(lang)['s'][i][1] as num) - 0.01)..freeze();
  drawings[s.draw]!(Pen(canvas), s, s.a);
}
