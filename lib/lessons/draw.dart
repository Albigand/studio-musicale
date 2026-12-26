import 'dart:math';

import 'package:flutter/painting.dart';

import '../core/music.dart' show Json;
import '../core/util.dart';
import 'pen.dart';
import 'scene.dart';

/// I disegni delle lezioni, tradotti riga per riga dal sito (DRAW in index.html): foglio alto 1080×1920.
/// Regole di movimento: ciò che arriva supera di poco il punto e torna ([back]), ciò che suona reagisce, niente resta fermo.
// ignore_for_file: curly_braces_in_flow_control_structures
const sheetW = 1080.0, sheetH = 1920.0, cx = 540.0, cy = 850.0, tau = pi * 2;
const vAmber = Color(0xFFFBBF24), vInk = Color(0xFFF3F4F6), vLine = Color(0xFF374151), vGreen = Color(0xFF34D399), vRed = Color(0xFFFB7185), vSky = Color(0xFF38BDF8), vIndigo = Color(0xFF818CF8), vBg = Color(0xFF0E1015);
const _white = Color(0xFFFFFFFF), _grey = Color(0xFF4B5563), _soft = Color(0xFF9CA3AF), _pale = Color(0xFFD1D5DB), _mid = Color(0xFF6B7280);

int pcHue(num n) => (43 + 30 * (n.round() % 12)) % 360;
Color hsl(num h, num s, num l, [double a = 1]) => HSLColor.fromAHSL(clamp01(a), h % 360.0, clamp01(s / 100), clamp01(l / 100)).toColor();
Color pcColor(num n, [num l = 66, double a = 1]) => hsl(pcHue(n), 88, l, a);
Color rgba(int r, int g, int b, double a) => Color.fromRGBO(r, g, b, clamp01(a));
double ease(double x) => (x = clamp01(x)) * x * (3 - 2 * x);
double easeOut(double x) => 1 - pow(1 - clamp01(x), 3).toDouble();
double back(double x) => 1 + 2.4 * pow(clamp01(x) - 1, 3) + 1.4 * pow(clamp01(x) - 1, 2);

double _n(Object? v, [double or = 0]) => v is num ? v.toDouble() : or;
bool _on(Object? v) => v != null && v != false && v != 0;
List<int> _ints(Object? v) => v is List ? [for (final x in v) (x as num).toInt()] : const [];
Color _col(Object? v, [Color or = vAmber]) => v is String ? Color(0xFF000000 | int.parse(v.substring(1), radix: 16)) : or;

typedef P = (double, double);
P polar(num i, num n, double r, [double y = cy]) {
  final t = (i / n) * tau - pi / 2;
  return (cx + cos(t) * r, y + sin(t) * r);
}

// ---------------------------------------------------------------- mattoni

void faded(Pen c, double al, void Function() f) {
  if (al <= 0.004) return;
  final g = c.alpha;
  c.alpha = g * min(1, al);
  f();
  c.alpha = g;
}

void disc(Pen c, double x, double y, double r, Object color) {
  c
    ..fill = color
    ..begin()
    ..arc(x, y, max(0, r))
    ..doFill();
}

void dot(Pen c, double x, double y, double r, Color color, [double on = 0]) {
  if (on > 0.02) faded(c, 0.28 * on, () => disc(c, x, y, r * (1.6 + on), color));
  c.glow(color, 26 + on * 30);
  disc(c, x, y, r * (1 + on * 0.25), color);
  c.noGlow();
  if (r > 11) faded(c, 0.45, () => disc(c, x - r * 0.26, y - r * 0.3, r * 0.34, _white));
}

/// Anello che si allarga da ciò che ha appena suonato.
void ripple(Pen c, double x, double y, double r, Color color, double dt, [double life = 0.9]) {
  if (!(dt >= 0 && dt < life)) return;
  final u = dt / life;
  faded(c, 0.75 * (1 - u) * (1 - u), () => c
    ..stroke = color
    ..width = 2 + 7 * (1 - u)
    ..begin()
    ..arc(x, y, r * (1 + 1.9 * easeOut(u)))
    ..doStroke());
}

void seg(Pen c, double x1, double y1, double x2, double y2, Object color, [double w = 4]) => c
  ..stroke = color
  ..width = w
  ..cap = StrokeCap.round
  ..begin()
  ..moveTo(x1, y1)
  ..lineTo(x2, y2)
  ..doStroke();

void curve(Pen c, double Function(double) f, double x0, double x1, Color color, [double w = 7, double g = 22]) {
  if (x1 - x0 < 4) return;
  c
    ..stroke = color
    ..width = w
    ..join = StrokeJoin.round
    ..cap = StrokeCap.round
    ..glow(color, g)
    ..begin();
  for (var x = x0; x <= x1; x += 4) {
    final y = f((x - x0) / (x1 - x0));
    x == x0 ? c.moveTo(x, y) : c.lineTo(x, y);
  }
  c
    ..doStroke()
    ..noGlow();
  if (w >= 6 && g > 0) {
    c // anima chiara, come un neon
      ..stroke = rgba(255, 255, 255, .5)
      ..width = w * 0.28
      ..doStroke();
  }
}

/// Velo di colore fra una curva e la sua linea di base.
void area(Pen c, double Function(double) f, double x0, double x1, double base, double reach, Color color, [double al = 0.26]) {
  if (x1 - x0 < 4) return;
  final g = Grad.linear(0, base - reach, 0, base + reach, [(0, color), (0.5, rgba(14, 16, 21, 0)), (1, color)]);
  c
    ..begin()
    ..moveTo(x0, base);
  for (var x = x0; x <= x1; x += 8) {
    c.lineTo(x, f((x - x0) / (x1 - x0)));
  }
  c
    ..lineTo(x1, base)
    ..close();
  faded(c, al, () => c
    ..fill = g
    ..doFill());
}

void box(Pen c, double x, double y, double w, double h, Object r, [Object? fill, Object? stroke, double lw = 3]) {
  c
    ..begin()
    ..roundRect(x, y, max(0, w), max(0, h), r);
  if (fill != null) {
    c
      ..fill = fill
      ..doFill();
  }
  if (stroke != null) {
    c
      ..stroke = stroke
      ..width = lw
      ..doStroke();
  }
}

void shade(Pen c, double x, double y, double w, double h, Object r, [double k = 0.5]) =>
    box(c, x, y, w, h, r, Grad.linear(0, y, 0, y + h, [(0, rgba(255, 255, 255, .16)), (0.25, rgba(14, 16, 21, 0)), (1, rgba(14, 16, 21, k))]));

double _shape(String? k, double p, double t, List<double>? h) => switch (k) {
      'tri' => 2 * (2 * (p - (p + 0.5).floorToDouble())).abs() - 1,
      'saw' => 2 * (p - (p + 0.5).floorToDouble()),
      'square' => sin(p * tau) + sin(3 * p * tau) / 3 + sin(5 * p * tau) / 5,
      'noise' => sin(p * 91.7 + sin(p * 37 + t * 19) * 5 + t * 40) * sin(p * 13.3 + t * 7) * 1.2,
      'mix' => () {
          var s = 0.0, sum = 0.0;
          for (final (i, v) in h!.indexed) {
            s += v * sin((i + 1) * p * tau);
            sum += v;
          }
          return s / max(1, sum * 0.62);
        }(),
      _ => sin(p * tau),
    };

/// Quale nota suona in questo momento.
Cue? _current(Scene s) => s.cues.where((q) => s.t >= q.at && q.n != null).lastOrNull;

typedef _Stop = ({double at, double x, double y});

class _Ball {
  _Ball(this.x, this.y, this.squash);
  double x, y, squash;
}

/// Pallina che salta da un appoggio all'altro; parte in anticipo e arriva sul suono.
_Ball? _hop(List<_Stop> stops, double t, [double high = 120]) {
  if (stops.isEmpty) return null;
  var i = 0;
  while (i + 1 < stops.length && t >= stops[i + 1].at) {
    i++;
  }
  final p = stops[i], q = i + 1 < stops.length ? stops[i + 1] : null;
  if (q == null || t < p.at) return _Ball(p.x, p.y, t < p.at ? 0 : exp(-(t - p.at) * 12));
  final gap = q.at - p.at, len = min(gap, 0.42), u = clamp01((t - (q.at - len)) / len), e = u * 0.35 + ease(u) * 0.65;
  return _Ball(p.x + (q.x - p.x) * e, p.y + (q.y - p.y) * e - 4 * u * (1 - u) * min(high, 40 + high * gap * 1.6), u > 0 ? 0 : exp(-(t - p.at) * 12));
}

void _ball(Pen c, _Ball? p, [double r = 26, Color color = vInk]) {
  if (p == null) return;
  c
    ..save()
    ..translate(p.x, p.y - r)
    ..scale(1 + 0.28 * p.squash, 1 - 0.28 * p.squash);
  dot(c, 0, r * 0.28 * p.squash, r, color, 0.25);
  c.restore();
}

const _whites = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6];
bool _black(int m) => const [1, 3, 6, 8, 10].contains(m % 12);
double _whiteAt(int m) => (m ~/ 12 * 7 + _whites[m % 12]).toDouble();

// ---------------------------------------------------------------- disegni

final drawings = <String, void Function(Pen c, Scene s, Json a)>{
  'wave': _wave, 'string': _string, 'keys': _keys, 'circle': _circle, 'rhythm': _rhythm, 'grid': _grid, 'liss': _liss, 'bars': _bars, 'big': _big, 'helix': _helix, 'beats': _beats, 'near': _near, //
  'path': _path, 'plot': _plot, 'steps': _steps, 'pend': _pend, 'cochlea': _cochlea, 'staff': _staff, 'neck': _neck, 'speed': _speed, 'cards': _cards, 'ratio': _ratio, 'flow': _flow,
};

/// Onde, una per riga: { rows: [{ k: forma, n: cicli, color, label, h: armonici }], follow: i cicli seguono la nota suonata }
void _wave(Pen c, Scene s, Json a) {
  final rows = a['rows'] as List, many = rows.length > 2, gap = many ? 260.0 : 400.0, amp0 = many ? 90.0 : rows.length > 1 ? 140.0 : 235.0, follow = _on(a['follow']);
  for (final (i, r) in rows.indexed) {
    final y = cy + (i - (rows.length - 1) / 2) * gap, q = follow ? _current(s) : null, last = follow ? s.cues.where((z) => z.n != null && s.t >= z.at).toList() : const <Cue>[];
    final b = last.length > 1 ? last[last.length - 2] : null;
    final pitch = q == null ? 69.0 : b == null ? q.n![0].toDouble() : b.n![0] + (q.n![0] - b.n![0]) * ease((s.t - q.at) / 0.14); // scivola da una nota all'altra
    final n = q == null ? _n(r['n']) : _n(r['n']) * pow(2, (pitch - 69) / 12), show = easeOut(s.t * 1.5 - i * 0.45), col = q != null ? pcColor(q.n![0]) : _col(r['color']), amp = amp0 * show * (0.82 + 0.18 * s.any);
    if (show <= 0) continue;
    final h = (r['h'] as List?)?.map(_n).toList(), v = _on(r['v']) ? _n(r['v']) : 0.55;
    seg(c, 80, y, 1000, y, const Color(0xFF1F2937), 3);
    double f(double u) => y - amp * sin((pi * min(1, min(u * 8, (1 - u) * 8))) / 2) * _shape(r['k'], u * n - s.T * v, s.T, h);
    final end = 80 + 920 * show;
    area(c, (u) => f(u * show), 80, end, y, amp * 1.1, col, 0.2 + 0.2 * s.any);
    curve(c, (u) => f(u * show), 80, end, col, 9, 22 + 22 * s.any);
    if (r['label'] != null) faded(c, show, () => c.text(s.L(r['label']), 80, y - amp0 - 40, 44, color: col, w: 700, align: TextAlign.left));
  }
}

/// Corda che vibra: { modes: [1, 2, 3] } sovrapposti in righe
void _string(Pen c, Scene s, Json a) {
  final m = _ints(a['modes']), one = m.length == 1, gap = min(330.0, 860 / m.length), amp = min(200.0, gap * 0.38);
  for (final (i, n) in m.indexed) {
    final y = cy + (i - (m.length - 1) / 2) * gap, show = one ? 1.0 : s.r * (m.length + 0.6) - i, col = one ? vAmber : pcColor(const [0, 0, 7, 0, 4, 7].elementAtOrNull(n - 1) ?? 0, 60 + n * 2);
    if (show <= 0) continue;
    final pluck = one ? 1.0 : back(show * 1.3), live = (_on(a['still']) ? 0.9 : 0.3 + 0.7 * max(s.any, 0.2)) * pluck, swing = cos(s.T * (13 + n * 4));
    faded(c, clamp01(show * 2), () {
      for (final k in const [1.0, 0.55, -0.55, -1.0]) {
        faded(c, k.abs() * 0.34, () => curve(c, (u) => y + k * amp * live * sin(u * n * pi), 120, 960, col, 3, 0));
      }
      curve(c, (u) => y + swing * amp * live * sin(u * n * pi), 120, 960, col, 10, 20 + 26 * s.any);
      dot(c, 120, y, 16, const Color(0xFF94A3B8));
      dot(c, 960, y, 16, const Color(0xFF94A3B8));
      for (var k = 1; k < n; k++) {
        dot(c, 120 + (840 * k) / n, y, 10, const Color(0xFFE5E7EB));
      }
      if (!one) c.text(n == 1 ? '1' : '1/$n', 62, y, 38, color: col, w: 700);
    });
  }
}

/// Tastiera: { from, to, lit: [note fisse], seq: accende lit una alla volta mentre la voce parla, name, ghost: [note barrate] }
/// Fra due scene con la tastiera l'inquadratura scorre da un gruppo di tasti all'altro.
void _keys(Pen c, Scene s, Json a) {
  final b = s.same ? s.prev! : a, k = ease(s.t / 0.7);
  double mix(double x, double y) => x + (y - x) * k;
  int i0(Json j, String f) => (j[f] as num).toInt();
  final start = mix(_whiteAt(i0(b, 'from')), _whiteAt(i0(a, 'from'))), count = mix(_whiteAt(i0(b, 'to')) - _whiteAt(i0(b, 'from')) + 1, _whiteAt(i0(a, 'to')) - _whiteAt(i0(a, 'from')) + 1);
  const wide = 960.0, x0 = 60.0;
  final w = wide / count, h = min(500.0, w * 4.5), y0 = cy - h / 2 + 70, lit = _ints(a['lit']), litB = _ints(b['lit']), ghost = _ints(a['ghost']), from = min(i0(a, 'from'), i0(b, 'from')), to = max(i0(a, 'to'), i0(b, 'to'));
  double at(int m) => x0 + (_whiteAt(m) - start) * w;
  double level(int m) {
    final i = lit.indexOf(m), was = s.same && litB.contains(m) ? 1 - k : 0.0;
    return clamp01(max(max(s.on(m), was), i < 0 ? 0 : _on(a['seq']) ? easeOut(s.r * (lit.length + 0.5) - i) : easeOut(s.t * 3)));
  }

  final all = [
    for (var m = from; m <= to; m++) (m: m, black: _black(m), v: level(m), x: _black(m) ? at(m) + w * 0.69 : at(m), w: _black(m) ? w * 0.62 : w, h: _black(m) ? h * 0.61 : h),
  ];
  bool inside(double x, double kw) => x > x0 - w * 0.5 && x + kw < x0 + wide + w * 0.5;
  c
    ..save()
    ..clip(x0 - 4, 0, wide + 8, sheetH);
  for (final q in all) {
    // fascio di luce sopra i tasti premuti
    if (q.v <= 0.02 || !inside(q.x, q.w)) continue;
    faded(c, q.v, () => c
      ..fill = Grad.linear(0, y0, 0, y0 - 380, [(0, pcColor(q.m, 62, 0.5)), (1, pcColor(q.m, 62, 0))])
      ..begin()
      ..moveTo(q.x + 3, y0)
      ..lineTo(q.x + q.w - 3, y0)
      ..lineTo(q.x + q.w + 22, y0 - 380)
      ..lineTo(q.x - 22, y0 - 380)
      ..doFill());
  }
  final ivory = Grad.linear(0, y0, 0, y0 + h, const [(0, Color(0xFFC3CAD6)), (0.12, Color(0xFFEEF1F5)), (1, Color(0xFFDFE3EA))]);
  final ebony = Grad.linear(0, y0, 0, y0 + h * 0.61, const [(0, Color(0xFF0B0D12)), (0.86, Color(0xFF2B3342)), (1, Color(0xFF141922))]);
  for (final black in const [false, true]) {
    for (final q in all) {
      if (q.black != black) continue;
      final down = 12 * q.v, r = min(16.0, q.w * 0.16), corners = [0.0, 0.0, r, r];
      box(c, q.x + 2, y0, q.w - 4, q.h + down, corners, black ? ebony : ivory, black ? const Color(0xFF0B0D12) : null, 3);
      if (q.v > 0.02) {
        faded(c, q.v, () {
          c.glow(pcColor(q.m), 44 * q.v);
          box(c, q.x + 2, y0, q.w - 4, q.h + down, corners, pcColor(q.m, black ? 58 : 68));
          c.noGlow();
          shade(c, q.x + 2, y0, q.w - 4, q.h + down, corners, 0.28);
        });
      }
      if (ghost.contains(q.m)) {
        faded(c, 0.78 * ease(s.t * 2), () {
          box(c, q.x + 2, y0, q.w - 4, q.h, corners, _grey);
          seg(c, q.x + q.w * 0.3, y0 + h * 0.76, q.x + q.w * 0.7, y0 + h * 0.86, vRed, 8);
          seg(c, q.x + q.w * 0.7, y0 + h * 0.76, q.x + q.w * 0.3, y0 + h * 0.86, vRed, 8);
        });
      }
    }
  }
  box(c, x0, y0 - 14, wide, 14, 4, const Color(0xFF7F1D1D));
  for (final (j, q) in s.cues.indexed) {
    // le note salgono dai tasti come scintille
    final dt = s.t - q.at;
    if (q.n == null || dt < 0 || dt > 1.5) continue;
    for (final m in q.n!) {
      final z = all.where((o) => o.m == m).firstOrNull;
      if (z == null) continue;
      for (var i = 0; i < 4; i++) {
        final u = clamp01(dt / (1 + i * 0.16)), sx = z.x + z.w / 2 + sin(dt * 3 + i * 2.1 + j) * (12 + 18 * i) * u;
        faded(c, (1 - u) * 0.9, () => disc(c, sx, y0 - 24 - easeOut(u) * (190 + 60 * i), (11 - 2 * i) * (1 - u * 0.5), pcColor(m, 74)));
      }
    }
  }
  c.restore();
  for (final q in all) {
    if ((lit.contains(q.m) || _on(a['name'])) && q.v > 0.3 && q.w > 30 && inside(q.x, q.w)) faded(c, q.v, () => c.text(s.note(q.m), q.x + q.w / 2, y0 + h + 62, min(52, q.w * 0.6), color: pcColor(q.m)));
  }
}

/// Cerchio di 12 note: { fifths: ordine per quinte, set: gradi da unire, seq, poly: riempito, count: etichette con diesis e bemolli, bad: note stonate }
void _circle(Pen c, Scene s, Json a) {
  const radius = 365.0;
  final off = a['off'] as Map?, poly = _on(a['poly']), seq = _on(a['seq']), walking = _on(a['walk']);
  int at(int pc) => _on(a['fifths']) ? (pc * 7) % 12 : pc;
  P pos(int pc) => polar(at(pc), 12, radius + (off != null && off['$pc'] != null ? _n(off['$pc']) * ease(s.t * 1.2) * (1 + 0.06 * sin(s.T * 9)) : 0));
  c
    ..stroke = vLine
    ..width = 3
    ..begin()
    ..arc(cx, cy, radius)
    ..doStroke()
    ..save()
    ..dash(const [3, 21], -s.T * 14)
    ..stroke = rgba(148, 163, 184, .35)
    ..width = 5
    ..begin()
    ..arc(cx, cy, radius - 34)
    ..doStroke()
    ..restore();
  final set = _ints(a['set']), n = seq ? s.r * (set.length + 0.4) : 99.0, walk = s.cues.where((q) => q.n != null && s.t >= q.at).toList(), heard = [for (final q in walk) q.n![0] % 12];
  final list = walking ? heard : set.take(max(0, n.ceil())).toList(), beat = 1 + 0.012 * sin(s.T * 2.4) + 0.03 * s.kick;
  P point(int pc) {
    final (x, y) = pos(pc);
    return poly ? (cx + (x - cx) * beat, cy + (y - cy) * beat) : (x, y);
  }

  if (poly && list.length > 2) {
    final g = Grad.radial(cx, cy, 40, cx, cy, radius, [(0, rgba(251, 191, 36, .05)), (1, rgba(251, 191, 36, .5))]);
    faded(c, (0.5 + 0.35 * s.any) * (seq ? 1 : ease(s.t * 1.5)), () {
      c
        ..fill = g
        ..begin();
      for (final (i, pc) in list.indexed) {
        final (x, y) = point(pc);
        i > 0 ? c.lineTo(x, y) : c.moveTo(x, y);
      }
      c
        ..close()
        ..doFill();
    });
  }
  for (final (i, pc) in list.indexed) {
    final closing = i + 1 >= list.length, next = !closing ? list[i + 1] : poly && list.length == set.length ? list[0] : null;
    if (next == null || _on(a['noLines'])) continue;
    final (x1, y1) = point(pc);
    final (x2, y2) = point(next);
    final k = walking ? (i == list.length - 2 ? easeOut((s.t - walk.last.at) / 0.24) : 1.0) : seq ? ease((n - i - 0.6) * 1.6) : 1.0;
    if (k <= 0) continue;
    final xk = x1 + (x2 - x1) * k, yk = y1 + (y2 - y1) * k, gr = Grad.linear(x1, y1, x2, y2, [(0, pcColor(pc)), (1, pcColor(next))]);
    faded(c, walking ? max(0.3, 1 - (list.length - 2 - i) * 0.09) : 1, () => seg(c, x1, y1, xk, yk, gr, 7));
    if (k < 1) dot(c, xk, yk, 12, _white, 0.6); // la punta che disegna
  }
  if (poly && !seq && list.length > 2) {
    final u = (s.T * 0.9) % list.length, i = u.floor();
    final (x1, y1) = point(list[i]);
    final (x2, y2) = point(list[(i + 1) % list.length]);
    for (var j = 0; j < 7; j++) {
      final v = clamp01(u - i - j * 0.045);
      faded(c, 0.8 - j * 0.11, () => disc(c, x1 + (x2 - x1) * v, y1 + (y2 - y1) * v, 9.0 - j, _white));
    }
  }
  final bad = _ints(a['bad']);
  for (var pc = 0; pc < 12; pc++) {
    final (x, y) = list.contains(pc) ? point(pc) : pos(pc);
    final i = list.indexOf(pc), v = max(s.onPc(pc), i < 0 ? 0.0 : 0.001);
    final (lx, ly) = polar(at(pc), 12, radius + 74);
    final all = _on(a['all']);
    final known = i >= 0 || v > 0.02 || all, col = bad.contains(pc) ? vRed : pcColor(pc), z = !known ? 1.0 : seq && i >= 0 ? back((n - i) * 1.8) : all && !s.same ? back(s.t * 2.4 - at(pc) * 0.1) : 1.0;
    if (known && z <= 0) {
      disc(c, x, y, 9, _grey);
      continue;
    }
    dot(c, x, y, known ? 25 * z : 9, known ? col : _grey, v);
    ripple(c, x, y, 30, col, s.sincePc(pc));
    if (known) faded(c, clamp01(z), () => c.text(s.note(pc), lx, ly, 46 * (1 + 0.16 * v), color: col));
    if (_on(a['count'])) {
      final q = at(pc);
      final (ix, iy) = polar(q, 12, radius - 82);
      c.text(q == 0 ? '0' : q <= 6 ? '$q♯' : '${12 - q}♭', ix, iy, 36 * back((s.t * 1.7 - q * 0.12) * 1.5), color: const Color(0xFFCBD5E1), w: 700);
    }
  }
  if (a['mid'] != null) c.text(s.L(a['mid']), cx, cy, 58);
}

/// Ritmo sul cerchio: { n: passi, layers: [{ hits, color }], step: secondi per passo, t0 } — la lancetta segue il suono
void _rhythm(Pen c, Scene s, Json a) {
  const radius = 375.0;
  final an = _n(a['n']), step = _n(a['step']), pos = (s.e - _n(a['t0'])) / step, run = pos >= 0 && pos < an * _n(a['reps'], 1), now = run ? pos % an : -1.0, seq = _on(a['seq']), layers = a['layers'] as List;
  if (run) {
    for (var j = 0; j < 26; j++) {
      final t0 = ((now - j * an * 0.0085) / an) * tau - pi / 2, d = (an * 0.0095 * tau) / an;
      faded(c, 0.2 * (1 - j / 26), () => c // scia della lancetta
        ..fill = _white
        ..begin()
        ..moveTo(cx, cy)
        ..arc(cx, cy, radius - 24, t0 - d, t0)
        ..doFill());
    }
  }
  for (final (k, l) in layers.indexed) {
    final r = radius - k * 125, n = _n(l['n'], an), hits = [for (final h in l['hits']) _n(h)], pts = [for (final h in hits) polar(h, n, r)], show = layers.length > 1 && !s.same ? clamp01(s.t * 1.4 - k * 0.8) : 1.0, color = _col(l['color']);
    if (show <= 0) continue;
    final m = seq ? (s.r * (pts.length + 0.5)).ceil() : pts.length;
    double since(int i) => run ? ((now - (hits[i] * an) / n + an) % an) * step : 9;
    final flash = [for (var i = 0; i < pts.length; i++) 1 - since(i) / 0.3].fold(0.0, max);
    faded(c, ease(show), () {
      c
        ..stroke = vLine
        ..width = 3
        ..begin()
        ..arc(cx, cy, r)
        ..doStroke();
      if (l['n'] == null || n > 4) {
        for (var i = 0; i < n; i++) {
          final (x, y) = polar(i, n, r);
          disc(c, x, y, 8, _grey);
        }
      }
      c.begin();
      for (final (i, (x, y)) in pts.take(m).indexed) {
        i > 0 ? c.lineTo(x, y) : c.moveTo(x, y);
      }
      if (m >= pts.length) c.close();
      faded(c, 0.13 + 0.16 * flash, () => c
        ..fill = color
        ..doFill());
      c
        ..stroke = color
        ..width = 8 + 3 * flash
        ..join = StrokeJoin.round
        ..glow(color, 20 + 20 * flash)
        ..doStroke()
        ..noGlow();
      for (final (i, (x, y)) in pts.take(m).indexed) {
        final d = since(i), z = seq ? back((s.r * (pts.length + 0.5) - i) * 1.6) : back(show * 1.4 - i * 0.05);
        dot(c, x, y, 27 * z, color, d < 0.28 ? 1 - d / 0.28 : 0);
        ripple(c, x, y, 30, color, d, 0.6);
      }
    });
  }
  if (run) {
    final (x, y) = polar(now, an, radius - 30);
    seg(c, cx, cy, x, y, rgba(243, 244, 246, .9), 7);
  }
  dot(c, cx, cy, run ? 15 : 9, run ? vInk : const Color(0xFF64748B), run ? s.kick : 0);
  if (a['mid'] != null) c.text(s.L(a['mid']), cx, cy + (run ? 60 : 0), 56);
}

/// Griglia di colpi: { rows: [{ p: 'x..x', color }], step, t0, reps, num: numeri sotto } — una pallina rimbalza da un colpo all'altro
void _grid(Pen c, Scene s, Json a) {
  final rows = a['rows'] as List, n = (rows[0]['p'] as String).length, lines = rows.length, reps = _n(a['reps'], 1).toInt(), w = min(124.0, 960 / n), x0 = cx - (w * n) / 2, tallest = lines > 1 ? 210.0 : 330.0, sep = lines > 1 ? 130.0 : 0.0;
  final top = cy - (lines * tallest + (lines - 1) * sep) / 2 + (lines > 1 ? 40 : 70), step = _n(a['step']), t0 = _n(a['t0']), pos = (s.e - t0) / step, run = pos >= 0 && pos < n * reps, now = run ? pos.floor() % n : -1;
  final start = s.t - s.e + t0; // quando parte il primo passo, in tempo di scena
  for (final (k, r) in rows.indexed) {
    final p = r['p'] as String, base = top + k * (tallest + sep) + tallest, col = _col(r['color']), stops = <_Stop>[], corner = min(20.0, w * 0.2);
    double tall(String ch) => (ch == 'X' ? 0.96 : 0.58) * tallest;
    seg(c, x0, base + 12, x0 + w * n, base + 12, const Color(0xFF242A36), 5);
    for (var i = 0; i < n; i++) {
      final ch = p[i], x = x0 + i * w, on = now == i, dt = run ? ((pos - i + n) % n) * step : 9.0, v = dt < 0.3 && run && pos >= i ? 1 - dt / 0.3 : 0.0, show = s.same ? back(s.t * 3.4 - i * 0.05) : back(s.t * 2.6 - i * 0.11);
      if (ch == '.') {
        disc(c, x + w / 2, base - 16, 9 * clamp01(show), on ? _soft : vLine);
        continue;
      }
      final hh = tall(ch) * show * (1 - 0.1 * v);
      if (v > 0) c.glow(col, 55 * v);
      box(c, x + w * 0.1, base - hh, w * 0.8, hh, corner, ch == 'X' || lines > 1 ? col : col.withValues(alpha: 0.6));
      c.noGlow();
      shade(c, x + w * 0.1, base - hh, w * 0.8, hh, corner, 0.5);
      if (v > 0) faded(c, v * 0.7, () => box(c, x + w * 0.1, base - hh, w * 0.8, hh, corner, const Color(0xFFFFF7D6)));
    }
    for (var q = 0; q < reps; q++) {
      for (var i = 0; i < n; i++) {
        if (p[i] != '.') stops.add((at: start + (q * n + i) * step, x: x0 + (i + 0.5) * w, y: base - tall(p[i]) - 6));
      }
    }
    final b = _hop(stops, s.t, lines > 1 ? 74 : 150);
    if (b != null && s.t < start) {
      b
        ..y -= sin(s.T * 3.4).abs() * 26
        ..squash = 0;
    }
    faded(c, ease(s.t * 2 - 0.7), () => _ball(c, b, min(28, w * 0.27), _white));
  }
  for (final (i, t) in ((a['num'] as List?) ?? const []).indexed) {
    if (_on(t) && t != '') c.text('$t', x0 + (i + 0.5) * w, top + lines * tallest + (lines - 1) * sep + 72, now == i ? 60 : 48, color: now == i ? vAmber : _soft);
  }
}

/// Figura di Lissajous: { a, b } si disegna mentre la voce parla · { list: [[a, b, nome]] } tante piccole
void _liss(Pen c, Scene s, Json a) {
  P at(num p, num q, double x, double y, double r, double t) {
    final open = pi / 2 + (p % 2 != 0 ? 0 : pi / (2 * q)) + (_on(a['drift']) ? s.T * 0.25 : 0); // sfasamento che tiene la figura aperta
    return (x + r * sin(p * t + open), y - r * sin(q * t));
  }

  void one(num p, num q, double x, double y, double r, double upto, Color col, double w, [bool core = false]) {
    final steps = min(1600, 220 * max(p, q));
    c
      ..stroke = col
      ..width = w
      ..join = StrokeJoin.round
      ..glow(col, w * 4)
      ..begin();
    for (var i = 0; i <= steps * upto; i++) {
      final (px, py) = at(p, q, x, y, r, (i / steps) * tau);
      i > 0 ? c.lineTo(px, py) : c.moveTo(px, py);
    }
    c
      ..doStroke()
      ..noGlow();
    if (core) {
      c
        ..stroke = rgba(255, 255, 255, .42)
        ..width = w * 0.28
        ..doStroke();
    }
  }

  void comet(num p, num q, double x, double y, double r, double t, double big) {
    for (var j = 22; j >= 0; j--) {
      final (px, py) = at(p, q, x, y, r, t - j * 0.018);
      faded(c, 0.75 * (1 - j / 23), () => disc(c, px, py, big * (1 - j / 30), _white));
    }
  }

  final list = a['list'] as List?;
  if (list != null) {
    final cols = list.length > 6 ? 4 : 3, size = 990 / cols;
    for (final (i, l) in list.indexed) {
      final p = l[0] as num, q = l[1] as num, z = back(s.t * 2.2 - i * 0.3), cue = s.cue(i), hot = cue != null && s.t >= cue.at && s.t < cue.at + cue.d;
      final x = 45 + size * ((i % cols) + 0.5), y = cy - ((list.length / cols).ceil() / 2 - i ~/ cols - 0.5) * (size + 70), r = size * 0.37 * z * (hot ? 1.1 : 1), col = pcColor(i * 5);
      if (z <= 0) continue;
      faded(c, hot ? 1 : 0.62, () {
        one(p, q, x, y, r, 1, col, hot ? 7 : 4, hot);
        if (hot) comet(p, q, x, y, r, s.T * 3, 7);
        c.text((l as List).length > 2 ? '${l[2]}' : '$q:$p', x, y + size * 0.52, hot ? 46 : 38, color: col, w: 700);
      });
    }
    return;
  }
  final p = a['a'] as num, q = a['b'] as num, k = _on(a['full']) ? 1.0 : ease(clamp01(s.r * 1.15)), col = _col(a['color']), r = 365 * (1 + 0.012 * sin(s.T * 2) + 0.035 * s.kick);
  if (k < 1) faded(c, 0.13, () => one(p, q, cx, cy, r, 1, col, 3)); // traccia di dove arriverà
  one(p, q, cx, cy, r, k, col, max(p, q) > 9 ? 5 : 8, true);
  comet(p, q, cx, cy, r, k < 1 ? k * tau : (s.T * 2.4) / max(1, max(p, q) / 3), 12);
  if (a['label'] != null) c.text('${a['label']}', cx, cy + 420, 50, color: col);
}

/// Barre: { v: [0..1], lab: [..], color, seq, hide: [indici spenti], hot: suona una barra alla volta }
void _bars(Pen c, Scene s, Json a) {
  List<double> values(Json j) => [for (final v in j['v']) _n(v)];
  final vs = values(a), n = vs.length, w = min(158.0, 960 / n), x0 = cx - (w * n) / 2, base = cy + 310, colors = a['colors'] as List?, lab = a['lab'] as List?;
  const tallest = 640.0;
  seg(c, x0, base, x0 + w * n, base, vLine, 5);
  final before = s.same && (s.prev!['v'] as List).length == n ? values(s.prev!) : null; // da una ricetta all'altra le barre cambiano altezza, non spariscono
  for (final (i, v) in vs.indexed) {
    final k = _on(a['seq']) ? back((s.r * (n + 0.5) - i) * 1.2) : before != null ? 1.0 : back(s.t * 2 - i * 0.12), off = _ints(a['hide']).contains(i), wasOff = before != null && _ints(s.prev!['hide']).contains(i), cue = s.cue(i);
    final hot = _on(a['hot']) && cue != null && s.t >= cue.at && s.t < cue.at + cue.d;
    final live = before != null ? before[i] + (v - before[i]) * back(s.t * 1.7 - i * 0.05) : v;
    final col = colors != null ? _col(colors[i]) : a['color'] != null ? _col(a['color']) : pcColor(const [0, 0, 7, 0, 4, 7, 10, 0].elementAtOrNull(i) ?? 0);
    final x = x0 + i * w + w * 0.13, bw = w * 0.74, dance = 1 + 0.035 * s.any * sin(s.T * 21 + i * 1.9), h = max(8.0, tallest * live * k * (hot ? 1.07 : 1) * dance), r = [min(18.0, bw * 0.3), min(18.0, bw * 0.3), 0.0, 0.0];
    if (off) {
      final fall = wasOff ? 1.0 : ease(s.t * 1.6 - 0.3);
      faded(c, 1 - fall, () => box(c, x, base - tallest * v * (1 - fall), bw, tallest * v * (1 - fall), r, col));
      c
        ..save()
        ..dash(const [14, 14], -s.T * 26);
      box(c, x, base - tallest * v, bw, tallest * v, 14, null, _on(a['pulse']) ? rgba(251, 191, 36, 0.5 + 0.5 * sin(s.T * 5)) : _mid, 5);
      c.restore();
    } else {
      if (hot) c.glow(col, 55);
      box(c, x, base - h, bw, h, r, col);
      c.noGlow();
      shade(c, x, base - h, bw, h, r, 0.5);
      if (hot) ripple(c, x + bw / 2, base - h, bw * 0.45, col, s.t - cue.at, 0.7);
    }
    if (lab != null) c.text(s.L(lab[i]), x + bw / 2, base + 54, min(48, w * 0.42) * (hot ? 1.25 : 1), color: off ? _mid : hot ? col : _pale, w: 700);
  }
}

/// Scritta grande al centro: { t: testo, sub } — le lettere arrivano una dopo l'altra
void _big(Pen c, Scene s, Json a) {
  final v = s.any, t = s.L(a['t']), px = min(_n(a['px'], 250), 1650 / max(3, t.length)), col = _col(a['color']);
  for (var i = 0; i < 3; i++) {
    final u = (s.T * 0.22 + i / 3) % 1;
    faded(c, 0.16 * (1 - u) * ease(s.t), () => c
      ..stroke = col
      ..width = 4
      ..begin()
      ..arc(cx, cy, 170 + 330 * u)
      ..doStroke());
  }
  final chars = [for (final r in t.runes) String.fromCharCode(r)], full = Pen.measure(t, px, 900);
  var done = '';
  for (final (i, ch) in chars.indexed) {
    final before = Pen.measure(done, px, 900), x = cx - full / 2 + before, w = Pen.measure(done + ch, px, 900) - before, z = back(s.t * 2.8 - i * min(0.16, 1.6 / chars.length));
    done += ch;
    if (z <= 0) continue;
    c
      ..save()
      ..translate(x + w / 2, cy + sin(s.T * 2.2 + i * 0.7) * 5)
      ..scale(z * (1 + v * 0.05), z * (1 + v * 0.05))
      ..glow(col, 34 + (v * 10).round() * 5) // a gradini: ogni lettera sfumata è un'immagine da tenere in memoria
      ..text(ch, 0, 0, px, color: col, w: 900)
      ..noGlow()
      ..restore();
  }
  if (a['sub'] != null) c.text(s.L(a['sub']), cx, cy + px * 0.5 + 70, 48, color: _soft, w: 700);
}

/// Spirale delle altezze: { run: scorre con la voce, only: evidenzia solo questa classe di note } — gira piano su sé stessa
void _helix(Pen c, Scene s, Json a) {
  final turn = 0.22 * sin(s.T * 0.5), run = _on(a['run']), only = (a['only'] as num?)?.toInt();
  double ang(double m) => ((m % 12) / 12) * tau - pi / 2 + turn;
  P at(double m) {
    final k = (m - 36) / 48, t = ang(m);
    return (cx + cos(t) * (350 - k * 30), cy + 350 - k * 700 + sin(t) * 84);
  }

  final end = run ? 36 + 48 * ease(s.r) : 84.0, parts = <(double, double)>[for (var m = 36.0; m < end; m += 0.25) (m, sin(ang(m)))];
  c.cap = StrokeCap.round;
  for (final (m, z) in stableSorted(parts, (x, y) => x.$2.compareTo(y.$2))) {
    final (x1, y1) = at(m);
    final (x2, y2) = at(min(end, m + 0.25));
    faded(c, 0.3 + 0.7 * ease((z + 1) / 1.4), () => seg(c, x1, y1, x2, y2, pcColor(m), 5 + 6 * ((z + 1) / 2)));
  }
  if (run && s.r < 1) {
    final (x, y) = at(end);
    dot(c, x, y, 17, _white, 0.7);
  }
  if (only != null) {
    final (x1, y1) = at(36.0 + only);
    final (x2, y2) = at(84.0 + only);
    c
      ..save()
      ..dash(const [10, 16], -s.T * 40);
    seg(c, x1, y1, x2, y2, pcColor(only, 66, 0.6), 5); // stesso nome, un piano sopra l'altro
    c.restore();
  }
  for (var m = 36; m <= end; m++) {
    if (only != null && m % 12 != only) continue;
    final (x, y) = at(m.toDouble());
    final v = s.on(m);
    ripple(c, x, y, 24, pcColor(m), s.since(m));
    if (only != null || v > 0.02) {
      dot(c, x, y, 21, pcColor(m), v);
      c.text('${s.note(m)}${m ~/ 12 - 1}', x, y - 58, 42 * (1 + 0.2 * v), color: pcColor(m));
    }
  }
}

/// Due battimenti: { hz: differenza } con l'inviluppo che pulsa
void _beats(Pen c, Scene s, Json a) {
  final hz = _n(a['hz']), base = cy + 215;
  double ph(double u) => u * 2 - s.T * 0.6 * (hz != 0 ? 1 : 0);
  for (final (dy, col, n) in [(-300.0, vAmber, 14.0), (-120.0, vSky, 14 + hz)]) {
    curve(c, (u) => cy + dy - 66 * sin(u * n * tau - s.T * 2), 110, 1000, col, 6, 12);
  }
  double env(double u) => hz != 0 ? cos((hz * pi * ph(u)) / 2).abs() : 1;
  area(c, (u) => base - 180 * env(u), 110, 1000, base, 190, vGreen, 0.3);
  area(c, (u) => base + 180 * env(u), 110, 1000, base, 190, vGreen, 0.3);
  faded(c, 0.6, () {
    for (final k in const [1, -1]) {
      curve(c, (u) => base + k * 180 * env(u), 110, 1000, vGreen, 4, 0);
    }
  });
  curve(c, (u) => base - 180 * env(u) * sin(u * 22 * tau - s.T * 2), 110, 1000, vGreen, 5, 16);
  c
    ..text('+', 62, cy - 210, 64, color: _soft)
    ..text('=', 62, base, 64, color: _soft);
}

/// Quanto manca: { cents, max } — una riga con il punto giusto e quello vero
void _near(Pen c, Scene s, Json a) {
  const w = 900.0;
  final top = _n(a['max']), cents = _n(a['cents']);
  double at(double v) => cx + (v / top) * (w / 2);
  final k = back(s.r * 1.4 - 0.2), x = at(cents * k), shake = s.any * 5 * sin(s.T * 40), draw = s.same ? 1.0 : easeOut(s.t * 1.6);
  seg(c, cx - (w / 2) * draw, cy, cx + (w / 2) * draw, cy, vLine, 8);
  for (var i = -10; i <= 10; i++) {
    final d = back(draw * 2.2 - i.abs() * 0.11), l = (i % 5 != 0 ? 20 : 38) * clamp01(d);
    if (l > 1) seg(c, at((i * top) / 10), cy - l, at((i * top) / 10), cy + l, _grey, 4);
  }
  final g = Grad.linear(cx, 0, max(cx + 1, x), 0, const [(0, vGreen), (1, vRed)]);
  if (x > cx + 2) {
    faded(c, 0.22, () => box(c, cx, cy - 74, x - cx, 148, 12, g));
    seg(c, cx, cy, x, cy, g, 14);
  }
  dot(c, cx, cy, 32, vGreen);
  c.text('0', cx, cy + 118, 56, color: vGreen);
  dot(c, x + shake, cy, 32, vRed, s.any);
  ripple(c, x, cy, 36, vRed, s.first);
  c
    ..text('+${s.number((cents * clamp01(k)).toStringAsFixed(1))}', x, cy - 158, 104, color: vRed, w: 900)
    ..text(s.L(const ['cents', 'cent', 'cents', 'Cent', 'cents', 'cents']), x, cy - 88, 40, color: vRed, w: 700);
}

/// Percorso di accordi: { items: ['I', …], sub: [nomi], kinds: ['M','m'], loop: il quarto torna al primo } si accende quello che suona
void _path(Pen c, Scene s, Json a) {
  final items = a['items'] as List, sub = a['sub'] as List?, kinds = a['kinds'] as List?, n = items.length, four = n == 4, cols = n > 4 ? 4 : n, gap = 990 / cols, r = four ? 128.0 : min(108.0, gap * 0.42), rows = (n / cols).ceil();
  const corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)];
  P at(int i) => four ? (cx + corners[i].$1 * 245, cy - 20 + corners[i].$2 * 235) : (45 + gap * ((i % cols) + 0.5) + (rows > 1 && i >= cols ? ((cols - (n - cols)) * gap) / 2 : 0), cy + (i ~/ cols - (rows - 1) / 2) * 340);
  final played = s.cues.where((x) => x.k != null && s.t >= x.at).toList(), q = played.where((x) => s.t < x.at + x.d + 0.05).lastOrNull, aHot = (a['hot'] as num?)?.toInt(), hot = q?.k ?? aHot;
  final from = played.length > 1 ? played[played.length - 2].k : s.same && s.prev!['hot'] != null && aHot != null ? (s.prev!['hot'] as num).toInt() : null;
  Color colOf(int i) => kinds?[i] == 'm' ? vIndigo : kinds?[i] == 'o' ? vRed : vAmber;
  for (var i = 0; i < (_on(a['loop']) ? n : n - 1); i++) {
    // i collegamenti scorrono nel verso del giro
    final (x1, y1) = at(i);
    final (x2, y2) = at((i + 1) % n);
    final len = sqrt(pow(x2 - x1, 2) + pow(y2 - y1, 2)), ux = (x2 - x1) / len, uy = (y2 - y1) / len;
    if (!four && y1 != y2) continue;
    final k = s.same ? 1.0 : ease(s.t * 1.8 - 0.4 - i * 0.2), up = four && y2 < y1 ? 72 : 0, down = four && y2 > y1 ? 72 : 0, e = len - 2 * (r + 16) - up - down;
    if (k <= 0) continue; // i tratti verticali lasciano posto al nome dell'accordo
    final ax = x1 + ux * (r + 16), ay = y1 + uy * (r + 16 + down), bx = ax + ux * e * k, by = ay + uy * e * k;
    c
      ..save()
      ..dash(const [16, 16], -s.T * 46);
    seg(c, ax, ay, bx, by, const Color(0xFF64748B), 6);
    c.restore();
    if (k > 0.95) {
      c
        ..fill = const Color(0xFF94A3B8)
        ..begin()
        ..moveTo(bx + ux * 10, by + uy * 10)
        ..lineTo(bx - ux * 14 - uy * 14, by - uy * 14 + ux * 14)
        ..lineTo(bx - ux * 14 + uy * 14, by - uy * 14 - ux * 14)
        ..doFill();
    }
  }
  for (final (i, t) in items.indexed) {
    final (x, y) = at(i);
    final on = hot == i, col = colOf(i), z = s.same ? 1.0 : back(s.t * 2.4 - i * 0.3), dt = q != null && on ? s.t - q.at : 9.0, rr = r * z * (on ? 1.1 + 0.05 * s.any : 1);
    if (z <= 0) continue;
    ripple(c, x, y, r * 1.1, col, dt, 0.8);
    if (on) c.glow(col, 60);
    disc(c, x, y, rr, on ? col : const Color(0xFF1C202A));
    c.noGlow();
    if (on) disc(c, x, y, rr, Grad.radial(x - rr * 0.35, y - rr * 0.4, 0, x, y, rr, [(0, rgba(255, 255, 255, .35)), (1, rgba(255, 255, 255, 0))]));
    c
      ..stroke = col
      ..width = 6
      ..begin()
      ..arc(x, y, rr)
      ..doStroke()
      ..text(s.L(t), x, y + 4, r * ('$t'.length > 3 ? 0.56 : 0.76) * z, color: on ? const Color(0xFF111827) : vInk, w: 900);
    if (sub != null) {
      final name = sub[i];
      faded(c, clamp01(z), () => c.text(name == null ? '' : name is num ? s.note(name.toInt()) + (kinds?[i] == 'm' ? 'm' : kinds?[i] == 'o' ? '°' : '') : s.L(name), x, y + r + 54, 46, color: on ? col : _soft, w: 700));
    }
  }
  final go = q != null ? s.t - q.at : aHot != null ? s.t - 0.1 : 9.0; // luce che corre dall'accordo di prima a quello nuovo
  if (from != null && hot != null && from != hot && go >= 0 && go < 0.34) {
    final (x1, y1) = at(from);
    final (x2, y2) = at(hot);
    for (var j = 0; j < 8; j++) {
      final u = ease(go / 0.3 - j * 0.05);
      faded(c, 0.9 - j * 0.1, () => disc(c, x1 + (x2 - x1) * u, y1 + (y2 - y1) * u, 17 - j * 1.6, colOf(hot)));
    }
  }
}

/// Curva che si disegna: { p: [[x, y]…] fra 0 e 1, mark: punto d'arrivo, color }
void _plot(Pen c, Scene s, Json a) {
  const base = cy + 340;
  double atX(double u) => 90 + u * 900;
  double atY(double v) => base - v * 660;
  final k = _on(a['still']) ? 1.0 : clamp01(s.p * 1.12), col = _col(a['color']), draw = s.same ? 1.0 : easeOut(s.t * 1.8), pts = a['p'] as List, second = a['second'] as List?, mark = a['mark'] as num?;
  seg(c, 90, base, 90 + 900 * draw, base, vLine, 5);
  seg(c, 90, base, 90, base - 680 * draw, vLine, 5);
  double along(List l, double u) {
    var i = 0;
    while (i < l.length - 2 && l[i + 1][0] < u) {
      i++;
    }
    return _n(l[i][1]) + (_n(l[i + 1][1]) - _n(l[i][1])) * ease((u - l[i][0]) / (l[i + 1][0] - l[i][0]));
  }

  double val(double u) => along(pts, u);
  final g = Grad.linear(0, atY(1), 0, base, [(0, col), (1, rgba(14, 16, 21, 0))]);
  if (k > 0.01) {
    faded(c, 0.3, () {
      c
        ..fill = g
        ..begin()
        ..moveTo(atX(0), base);
      for (var i = 0; i <= 90; i++) {
        c.lineTo(atX((i / 90) * k), atY(val((i / 90) * k)));
      }
      c
        ..lineTo(atX(k), base)
        ..doFill();
    });
  }
  if (second != null) curve(c, (u) => atY(along(second, u * k)), atX(0), atX(k), _mid, 7, 0);
  curve(c, (u) => atY(val(u * k)), atX(0), atX(k), col, 12, 28);
  final x = atX(k), y = atY(val(k));
  c
    ..save()
    ..dash(const [6, 14]);
  seg(c, x, y + 30, x, base, rgba(243, 244, 246, .3), 4);
  c.restore();
  for (var i = 0; i < 9; i++) {
    final u = (s.T * 0.8 + i / 9) % 1, q = i * 2.4;
    faded(c, (1 - u) * 0.75, () => disc(c, x - 90 * u + sin(q) * 14, y + (cos(q) * 34 + 24) * u, 6 * (1 - u), col)); // scintille dietro la punta
  }
  dot(c, x, y, 24, _white, max(0.2, s.any));
  for (final q in s.cues) {
    ripple(c, x, y, 30, col, s.t - q.at);
  }
  if (mark != null && k > mark) {
    final z = back((k - mark) * 14), mx = atX(mark.toDouble()), my = atY(val(mark.toDouble()));
    dot(c, mx, my, 26 * z, vGreen, 0.6 + 0.4 * sin(s.T * 5));
    ripple(c, mx, my, 30, vGreen, (s.T * 1.1) % 1.3, 1.2);
  }
  for (final l in (a['lab'] as List?) ?? const []) {
    if (k > l[0] - 0.05) c.text(s.L(l[2]), atX(_n(l[0])), atY(_n(l[1])), 42, color: _col((l as List).elementAtOrNull(3), _pale), w: 700);
  }
}

/// Scala a gradini: { st: [2, 2, 1…], root } una pallina sale i gradini insieme alle note
void _steps(Pen c, Scene s, Json a) {
  final st = _ints(a['st']), n = st.length, w = 980 / (n + 1), sum = st.fold(0, (x, y) => x + y), h = 600 / sum, root = (a['root'] as num).toInt(), top = <double>[], tone = <int>[], seq = _on(a['seq']);
  const base = cy + 330;
  double at(int i) => 50 + i * w;
  final before = s.same ? (s.prev!['root'] as num).toInt() : root, k = before != root ? ease(s.t / 0.7) : 1.0, shift = (before - root) * (1 - k); // stessa forma, altra partenza: i gradini scivolano
  var semi = 0;
  for (var i = 0; i <= n; i++) {
    tone.add(root + semi);
    top.add(base - 50 - semi * h + shift * h);
    semi += i < n ? st[i] : 0;
  }
  const corners = [14.0, 14.0, 0.0, 0.0];
  for (var i = 0; i <= n; i++) {
    final m = tone[i], show = seq ? back((s.r * (n + 1.5) - i) * 1.3) : s.same ? 1.0 : back(s.t * 2.6 - i * 0.18), v = s.on(m), y = base - (base - top[i]) * show + 8 * v;
    if (show <= 0) continue;
    if (v > 0.02) c.glow(pcColor(m), 55 * v);
    box(c, at(i) + 5, y, w - 10, base - y, corners, v > 0.02 ? pcColor(m, 50 + 16 * v) : hsl(pcHue(m), 52, 40));
    c.noGlow();
    shade(c, at(i) + 5, y, w - 10, base - y, corners, 0.55);
    c.text(s.note(m), at(i) + w / 2, base + 50, 46 * (1 + 0.2 * v), color: pcColor(m));
    if (i < n) {
      faded(c, clamp01(show), () {
        final half = st[i] == 1, yy = top[i + 1] - 62 + (half ? 5 * sin(s.T * 6) : 0);
        if (half) disc(c, at(i + 1), yy, 36, rgba(251, 113, 133, .18));
        c.text(half ? '½' : '1', at(i + 1), yy, half ? 54 : 44, color: half ? vRed : _soft);
      });
    }
  }
  final stops = <_Stop>[for (final q in s.cues) if (q.n != null && tone.contains(q.n![0])) (at: q.at, x: at(tone.indexOf(q.n![0])) + w / 2, y: top[tone.indexOf(q.n![0])])], p = _hop(stops, s.t, 120);
  if (p != null) {
    if (s.t < stops[0].at) p.y -= sin(s.T * 3.4).abs() * 22;
    faded(c, ease(s.t * 2 - 0.8), () => _ball(c, p, 27, _white));
  }
}

/// Metronomo a pendolo: { bpm } oscilla con i colpi
void _pend(Pen c, Scene s, Json a) {
  final bpm = _n(a['bpm']), beat = 60 / bpm, free = _on(a['free']), live = s.e >= 0 || free, t0 = free ? s.t : s.e, rest = 0.52 * ease((s.e + 0.9) / 0.8); // prima del via si porta in posizione
  double angle(double t) => 0.52 * sin((t / beat) * pi + pi / 2);
  const px = cx, py = cy + 300, len = 640.0;
  final th = live ? angle(t0) : rest;
  c
    ..join = StrokeJoin.round
    ..begin()
    ..moveTo(cx - 100, cy - 370)
    ..lineTo(cx + 100, cy - 370)
    ..lineTo(cx + 250, cy + 365)
    ..lineTo(cx - 250, cy + 365)
    ..close()
    ..fill = Grad.linear(0, cy - 370, 0, cy + 365, const [(0, Color(0xFF1E2330)), (1, Color(0xFF12151D))])
    ..doFill()
    ..stroke = vLine
    ..width = 7
    ..doStroke();
  for (var i = -6; i <= 6; i++) {
    final q = i * 0.087;
    seg(c, px + sin(q) * 560, py - cos(q) * 560, px + sin(q) * 584, py - cos(q) * 584, _grey, 4);
  }
  if (live) {
    for (var j = 6; j > 0; j--) {
      final q = angle(max(0, t0 - j * 0.022));
      faded(c, 0.16 * (1 - j / 7), () => seg(c, px, py, px + sin(q) * len, py - cos(q) * len, const Color(0xFFE5E7EB), 10));
    }
  }
  final bx = px + sin(th) * len * 0.64, by = py - cos(th) * len * 0.64;
  seg(c, px, py, px + sin(th) * len, py - cos(th) * len, _pale, 11);
  dot(c, bx, by, 46, vAmber, s.kick);
  ripple(c, bx, by, 50, vAmber, s.first, 0.6);
  dot(c, px, py, 18, const Color(0xFF94A3B8));
  c
    ..text('${a['bpm']}', cx, cy + 455, 104 * (1 + 0.06 * s.kick), color: vAmber, w: 900)
    ..text('BPM', cx + 60 + 34 * '${a['bpm']}'.length, cy + 470, 40, color: _soft, w: 700, align: TextAlign.left);
}

/// Chiocciola dell'orecchio: { at: 0 = entrata (acuti), 1 = fondo (gravi), open: srotolata }
void _cochlea(Pen c, Scene s, Json a) {
  const parts = 170;
  final q = _current(s), open = _on(a['open']), k0 = s.same && _on(s.prev!['open']) ? 1 : 0, k = open ? ease(s.r * 1.6) : k0 * (1 - ease(s.t / 0.9)), aim = q != null ? clamp01(1 - (q.n![0] - 36) / 60) : a['at'] == null ? ease(s.r) : _n(a['at']), where = aim + 0.012 * sin(s.T * 3);
  P at(double u) {
    final t = u * 2.6 * tau, r = 385 * pow(max(0, 1 - u * 0.86), 1.05), x = cx + 40 + cos(t + 2.6) * r, y = cy + sin(t + 2.6) * r, x2 = 90 + u * 900;
    return (x + (x2 - x) * k, y + (cy - y) * k);
  }

  for (var i = 0; i < parts; i++) {
    final u = i / parts;
    final (x1, y1) = at(u);
    final (x2, y2) = at(u + 1 / parts);
    final near = exp(-pow((u - where) * 9, 2)) * (q != null ? max(0.2, s.any) : 0.8), run = 0.25 * max(0, sin(u * 22 - s.T * 5)); // un'onda leggera percorre sempre la chiocciola
    seg(c, x1, y1, x2, y2, hsl(43 + 260 * (1 - u), 50 + 40 * near, 36 + 34 * near + 10 * run), (74 - u * 40) * (1 - 0.35 * k) + near * 18 * (0.6 + 0.4 * sin(s.T * 30 + i)));
    if (_on(a['hair']) && i % 4 == 0) {
      final dead = _on(a['dead']) && i > 6 && i < 70 && s.r > 0.3 + (i / 70) * 0.35, sway = sin(s.T * 6 + i * 0.5) * (dead ? 0 : 7), fall = dead ? 26 : 0;
      seg(c, x1, y1, x1 + (cx - x1) * 0.12 + sway, y1 - (k != 0 ? 84 : 0) + (cy - y1) * 0.12 + sway + fall, dead ? vLine : vInk, dead ? 4 : 5);
    }
  }
  if (q != null) {
    final (x, y) = at(clamp01(where));
    ripple(c, x, y, 44, _white, s.t - q.at);
  }
  final z = open ? ease(s.r * 2 - 0.8) : 0.0;
  if (z > 0) {
    seg(c, cx - 450 * z, cy + 116, cx + 450 * z, cy + 116, _soft, 5);
    for (final d in const [-1, 1]) {
      seg(c, cx + d * 450 * z, cy + 96, cx + d * 450 * z, cy + 136, _soft, 5);
    }
    c.text('${(35 * z).round()} mm', cx, cy + 200, 92, color: vAmber, w: 900);
  }
}

/// Pentagramma: { notes: [[midi, durata: 1 | 2 | 4, alterazione]], seq, clef: evidenzia la chiave, names, shape: disegna il profilo della melodia }
void _staff(Pen c, Scene s, Json a) {
  const gap = 74.0, bottom = cy + gap * 2;
  int deg(int m, String? acc) {
    final b = acc == '♭' ? m + 1 : m;
    return (b ~/ 12 - 5) * 7 + _whites[b % 12] - 2;
  }

  double atY(num d) => bottom - (d * gap) / 2;
  final draw = s.same ? 1.0 : easeOut(s.t * 1.7), clef = _on(a['clef']), notes = [for (final x in a['notes'] as List) (m: x[0] as int, d: _n((x as List).elementAtOrNull(1), 1), acc: x.elementAtOrNull(2) as String?)], sub = a['sub'] as List?;
  for (var i = 0; i < 5; i++) {
    final z = clamp01(draw * 1.6 - i * 0.15);
    if (z > 0) seg(c, 60, bottom - i * gap, 60 + 960 * z, bottom - i * gap, _mid, 5);
  }
  final hot = clef ? 0.5 + 0.5 * sin(s.T * 4) : 0.0, gy = atY(2);
  const z0 = gap / 62;
  if (hot > 0) {
    c.glow(vAmber, 30 * hot);
    seg(c, 60, gy, 60 + 960 * ease(s.r * 1.6), gy, rgba(251, 191, 36, 0.5 + 0.5 * hot), 9);
    c.noGlow();
  }
  c
    ..save()
    ..translate(150, gy)
    ..scale(z0 * (1 + 0.04 * hot), z0 * (1 + 0.04 * hot))
    ..stroke = clef ? vAmber : const Color(0xFFE5E7EB)
    ..width = 9
    ..cap = StrokeCap.round
    ..join = StrokeJoin.round;
  if (clef) c.glow(vAmber, 24 * hot);
  c // chiave di violino
    ..begin()
    ..moveTo(4, 22)
    ..curveTo(-30, 14, -26, -34, 8, -34)
    ..curveTo(58, -34, 58, 50, 2, 50)
    ..curveTo(-74, 50, -76, -46, -22, -98)
    ..curveTo(34, -150, 44, -196, 24, -238)
    ..curveTo(-14, -216, -14, -160, -4, -110)
    ..lineTo(26, 96)
    ..curveTo(32, 142, -26, 150, -32, 112)
    ..doStroke()
    ..noGlow()
    ..restore();
  final n = notes.length, w = 760 / max(n, 1);
  P at(int i) => (250 + (i + 0.5) * w, atY(deg(notes[i].m, notes[i].acc)));
  if (_on(a['shape'])) {
    final u = clamp01(s.r * 1.1) * (n - 1);
    c.begin();
    for (var i = 0.0; i <= u + 0.001; i += 0.05) {
      final j = min(n - 2, i.floor()), f = ease(i - j);
      final (x1, y1) = at(j);
      final (x2, y2) = at(j + 1);
      final x = x1 + (x2 - x1) * (i - j), y = y1 + (y2 - y1) * f;
      i > 0 ? c.lineTo(x, y) : c.moveTo(x, y);
    }
    c
      ..width = 46
      ..cap = StrokeCap.round
      ..join = StrokeJoin.round
      ..stroke = rgba(251, 191, 36, .26)
      ..doStroke();
  }
  for (final (i, (:m, :d, :acc)) in notes.indexed) {
    final (x, y1) = at(i);
    final d0 = deg(m, acc), z = _on(a['seq']) ? s.r * (n + 0.5) - i : s.t * 2.4 - i * 0.22, y = y1 - (1 - back(z * 1.3)) * 170, v = s.on(m), col = v > 0.02 ? pcColor(m) : vInk; // le note cadono sul rigo e rimbalzano
    if (z <= 0) continue;
    faded(c, clamp01(z * 2.5), () {
      for (var l = -2; l >= d0; l -= 2) {
        seg(c, x - 62, atY(l), x + 62, atY(l), _mid, 5);
      }
      for (var l = 10; l <= d0; l += 2) {
        seg(c, x - 62, atY(l), x + 62, atY(l), _mid, 5);
      }
      ripple(c, x, y, 46, pcColor(m), s.since(m));
      if (v > 0.02) c.glow(col, 55 * v);
      c
        ..save()
        ..translate(x, y)
        ..rotate(-0.35)
        ..scale(1 + 0.16 * v, 1 + 0.16 * v)
        ..begin()
        ..oval(44, 31);
      if (d == 1) {
        c
          ..fill = col
          ..doFill();
      } else {
        c
          ..stroke = col
          ..width = 10
          ..doStroke();
      }
      c.restore();
      if (d < 4) {
        final up = d0 < 4;
        seg(c, x + (up ? 39 : -39), y, x + (up ? 39 : -39), y + (up ? -225 : 225), col, 8);
      }
      c.noGlow();
      if (acc != null) c.text(acc, x - 84, y - 4, 100 * back(z * 1.2 - 0.4), color: vRed, w: 700);
      if (_on(a['names'])) {
        c.text(s.note(m, acc), x, bottom + 220, 54 * (1 + 0.16 * v), color: pcColor(m));
      } else if (sub != null) {
        c.text('${sub[i]}', x, bottom + 220, 78, color: vAmber);
      }
    });
  }
}

/// Manico della chitarra: { n: tasti mostrati, seq, press: tasto premuto, half: segna le metà }
void _neck(Pen c, Scene s, Json a) {
  double viewOf(Json j) => _n(j['view'], 24);
  final n = _n(a['n'], 12).toInt(), view = s.same ? viewOf(s.prev!) + (viewOf(a) - viewOf(s.prev!)) * ease(s.t / 0.9) : viewOf(a);
  const wide = 960.0, x0 = 66.0, y0 = cy - 175, h = 350.0;
  final long = wide / (1 - pow(2, -view / 12)), q = _current(s), all = s.cues.where((z) => z.n != null && s.t >= z.at).toList(), open = _n(a['open'], 40), vib = s.any;
  double at(num f) => x0 + long * (1 - pow(2, -f / 12));
  final f1 = q != null ? q.n![0] - open : _n(a['press']), f0 = all.length > 1 ? all[all.length - 2].n![0] - open : 0.0, f = q != null ? f0 + (f1 - f0) * easeOut((s.t - q.at) / 0.1) : f1; // il dito scivola lungo la corda
  box(c, x0, y0, wide, h, 14, Grad.linear(0, y0, 0, y0 + h, const [(0, Color(0xFF241309)), (0.5, Color(0xFF452A17)), (1, Color(0xFF241309))]), const Color(0xFF5C3822), 5);
  box(c, x0 - 16, y0 - 8, 16, h + 16, 5, const Color(0xFFF8FAFC));
  final shown = _on(a['seq']) ? s.r * (n + 1) : n.toDouble();
  for (var i = 1; i <= n; i++) {
    final k = back((shown - i + 1) * 1.4), mid = (at(i) + at(i - 1)) / 2, w = at(i) - at(i - 1), octave = i % 12 == 0;
    if (k <= 0 || at(i) > x0 + wide + 4) break;
    if (const [3, 5, 7, 9, 15, 17, 19, 21].contains(i)) faded(c, 0.55 * clamp01(k), () => disc(c, mid, cy + 84, min(15, w * 0.24), const Color(0xFFD9C7AE)));
    if (octave) {
      faded(c, 0.7 * clamp01(k), () {
        for (final d in const [-84, 84]) {
          disc(c, mid, cy + d, min(15, w * 0.24), const Color(0xFFFDE68A));
        }
      });
    }
    final mh = (h / 2 - 6) * k;
    seg(c, at(i), cy - mh, at(i), cy + mh, octave ? vAmber : const Color(0xFFCBD5E1), octave ? 11 : 7);
    if (const [3, 5, 7, 9, 12, 15, 17, 19, 21, 24].contains(i)) c.text('$i', mid, y0 + h + 52, min(42, max(24, w * 1.1)), color: octave ? vAmber : _soft, w: 700);
  }
  final xs = at(f);
  seg(c, x0, cy, xs, cy, _soft, 6);
  if (vib > 0.02) {
    for (final k in const [1, -1]) {
      faded(c, 0.3 * vib, () => curve(c, (u) => cy + k * sin(u * pi) * 58 * vib, xs, x0 + wide, vAmber, 3, 0));
    }
  }
  curve(c, (u) => cy + sin(u * pi) * 58 * vib * sin(s.T * 60), xs, x0 + wide, vAmber, 9, 22);
  if (f > 0) {
    dot(c, xs - 16, cy, 30, vAmber, vib);
    if (q != null) ripple(c, xs - 16, cy, 34, vAmber, s.t - q.at);
  }
  if (_on(a['half'])) {
    for (final (i, z) in const [0, 12, 24].indexed) {
      final xa = at(z), xb = at(z + 12), k = ease(s.r * 3 - i);
      if (xb <= x0 + wide + 2 && k > 0) {
        seg(c, xa + 8, y0 - 66, xa + 8 + (xb - xa - 16) * k, y0 - 66, vGreen, 9);
        c.text('1/${2 << i}', (xa + xb) / 2, y0 - 122, 58 * back(k), color: vGreen);
      }
    }
  }
}

/// Colpi che accelerano fino a diventare un'onda: { from, to } colpi al secondo
void _speed(Pen c, Scene s, Json a) {
  final from = _n(a['from']), k = clamp01(s.e >= 0 ? s.e / (_on(a['dur']) ? _n(a['dur']) : 2) : 0), hz = from * pow(_n(a['to']) / from, k), n = hz * 1.6, blend = ease((log(hz) / ln2 - 3.6) / 2);
  const y = cy - 80;
  faded(c, 1 - blend * 0.85, () {
    for (var i = 0; i < min(n, 60); i++) {
      final u = (i + 1 - ((s.T * min(hz, 6)) % 1)) / n;
      if (u > 1 || u < 0) continue;
      final x = 80 + u * 920, near = exp(-u * 7), hh = 170 * (0.75 + 0.35 * near);
      if (near > 0.4) c.glow(vAmber, 40 * near);
      seg(c, x, y - hh, x, y + hh, vAmber, max(4, 20 - n * 0.3));
      c.noGlow();
    }
  });
  double f(double u) => y - 175 * sin(u * tau * min(14, n / 6) - s.T * 9);
  if (blend > 0.01) {
    faded(c, blend, () {
      area(c, f, 80, 1000, y, 180, vAmber, 0.3);
      curve(c, f, 80, 1000, vAmber, 11);
    });
  }
  c
    ..text('${hz.round()}', cx, cy + 240, 190 * (1 + 0.05 * s.any), w: 900)
    ..text(s.L(const ['per second', 'al secondo', 'par seconde', 'pro Sekunde', 'por segundo', 'por segundo']), cx, cy + 370, 50, color: _soft, w: 700);
}

/// Riquadri che compaiono uno alla volta: { items: [testi] }
void _cards(Pen c, Scene s, Json a) {
  final items = a['items'] as List, n = items.length;
  const h = 160.0, gap = 34.0;
  final y0 = cy - (n * h + (n - 1) * gap) / 2, at = s.r * (n + 0.3), last = min(n - 1, at.floor());
  for (final (i, t) in items.indexed) {
    final z = at - i, k = back(z * 1.5), y = y0 + i * (h + gap) + sin(s.T * 1.6 + i * 1.3) * 5, col = pcColor(i * 5), hot = i == last, label = s.L(t);
    if (z <= 0) continue;
    faded(c, clamp01(z * 3), () {
      final x = 90 + (1 - k) * (i.isOdd ? 260 : -260);
      if (hot) c.glow(col, 34);
      box(c, x, y, 900, h, 36, const Color(0xFF161922), col, hot ? 7 : 4);
      c.noGlow();
      box(c, x + 26, y + 34, 12, h - 68, 6, col);
      c.text(label, x + 460, y + h / 2 + 2, min(66, 1330 / max(10, label.length)));
    });
  }
}

/// Lungo e corto: { rows: [{ parts: [2, 1], label }] } proporzioni che cambiano; una luce le percorre a tempo
void _ratio(Pen c, Scene s, Json a) {
  final rows = a['rows'] as List, hh = rows.length > 2 ? 150.0 : 190.0, step = hh + 120, sweep = (s.T * 0.42) % 1;
  for (final (k, r) in rows.indexed) {
    final parts = [for (final p in r['parts']) _n(p)], y = cy + 20 + (k - (rows.length - 1) / 2) * step - hh / 2, sum = parts.fold(0.0, (x, z) => x + z) * 2, z = s.r * (rows.length + 0.6) - k;
    var x = 60.0;
    if (z <= 0) continue;
    for (final (i, p) in [...parts, ...parts].indexed) {
      final w = (960 * p) / sum, g = back(z * 1.8 - i * 0.22), light = 60 + 960 * sweep, on = light >= x && light < x + w, col = i.isOdd ? vSky : vAmber;
      if (g > 0) {
        if (on) c.glow(col, 40);
        box(c, x + 6, y + (hh * (1 - g)) / 2, (w - 12) * min(1, g), hh * g, 24, col);
        c.noGlow();
        shade(c, x + 6, y + (hh * (1 - g)) / 2, (w - 12) * min(1, g), hh * g, 24, on ? 0.1 : 0.5);
      }
      x += w;
    }
    faded(c, clamp01(z * 2), () => c.text(s.L(r['label']), 66, y - 40, 48, color: const Color(0xFFCBD5E1), w: 700, align: TextAlign.left));
  }
}

// ---------------------------------------------------------------- sfondo e prima lezione

double _hash(num i, double k) {
  final v = sin(i * k) * 43758.5;
  return v - v.floorToDouble();
}

final _dust = [for (var i = 0; i < 110; i++) (_hash(i + 1, 12.99), _hash(i + 1, 78.23), _hash(i + 1, 37.72), _hash(i + 1, 9.17))];

/// Lo spazio dietro il disegno: pulviscolo che va alla deriva e si accende al passaggio di ogni suono.
void drawAir(Pen c, Scene s) {
  final near = s.cues.where((q) => s.t >= q.at && s.t < q.at + 1.3).toList(), last = near.sublist(max(0, near.length - 3)), q = last.lastOrNull, hue = q?.n != null ? pcHue(q!.n![0]) : 239;
  c
    ..fill = Grad.radial(cx, cy, 60, cx, cy, 800, [(0, hsl(hue, 84, 67, 0.09 + 0.1 * s.any)), (1, hsl(hue, 84, 67, 0))])
    ..begin()
    ..roundRect(0, 0, sheetW, sheetH, 0)
    ..doFill();
  final lit = hsl(hue, 90, 76);
  for (final (a, b, z, p) in _dust) {
    final x0 = (a * 1180 + s.T * (6 + 16 * z) + 40 * sin(s.T * 0.3 + p * 9)).remainder(1180) - 50, y0 = 1420 - ((b * 1120 + s.T * (10 + 26 * z)) % 1120), dx = x0 - cx, dy = y0 - cy, len = sqrt(dx * dx + dy * dy), d = len == 0 ? 1.0 : len;
    var hit = 0.0;
    for (final o in last) {
      final u = s.t - o.at, f = (d - u * 760) / 95;
      hit = max(hit, exp(-f * f) * (1 - u / 1.3));
    }
    final edge = clamp01((y0 - 330) / 90) * clamp01((1400 - y0) / 90);
    faded(c, (0.1 + 0.2 * z + 0.6 * hit) * edge, () => disc(c, x0 + (dx / d) * 26 * hit, y0 + (dy / d) * 26 * hit, 2 + 3.4 * z + 3 * hit, hit > 0.15 ? lit : const Color(0xFF94A3B8)));
  }
}

const _flowBase = {'amp': 0.0, 'n': 1.0, 'noise': 0.0, 'saw': 0.0, 'str': 0.0, 'wrap': 0.0, 'air': 1.0, 'hue': 43.0, 'quiz': 0.0};
final _grains = [for (var i = 0; i < 21 * 17; i++) ((i % 21) / 20 + (_hash(i, 12.99) - 0.5) * 0.035, (i ~/ 21) / 16 + (_hash(i, 78.23) - 0.5) * 0.045, _hash(i, 37.7))];

/// La prima lezione è una scena sola che si trasforma: corda, rumore, onda regolare, disegno, domanda. Ogni scena dice da dove parte (from) e dove arriva (to).
void _flow(Pen c, Scene s, Json a) {
  Map<String, double> full(Object? j) => {for (final e in _flowBase.entries) e.key: _n((j as Map?)?[e.key], e.value)};
  final k = ease(s.t / 0.9), from = full(a['from']), to = full(a['to']), v = {for (final q in _flowBase.keys) q: from[q]! + (to[q]! - from[q]!) * k};
  final far = min(1.0, (to['hue']! - from['hue']!).abs() / 90), dip = 1 - (2 * k - 1).abs(); // da un colore all'altro passando dal chiaro, senza attraversare l'arcobaleno
  var col = hsl(k < 0.5 ? from['hue']! : to['hue']!, 92 - 70 * far * dip, 62 + 20 * far * dip), n = v['n']!;
  if (_on(a['follow'])) {
    // la linea segue la nota che suona, scivolando dall'una all'altra
    final on = s.cues.where((q) => q.n != null && s.t >= q.at).toList();
    if (on.isNotEmpty) {
      final q = on.last, m0 = on.length > 1 ? on[on.length - 2].n![0] : 69, m = m0 + (q.n![0] - m0) * ease((s.t - q.at) / 0.16);
      n = to['n']! * pow(2, (m - 69) / 12);
      col = pcColor(q.n![0]);
    }
  }
  final live = 0.5 + 0.5 * s.any, amp = v['amp']! * live, ph = s.T * 0.62, vNoise = v['noise']!, vSaw = v['saw']!, vStr = v['str']!, vWrap = v['wrap']!, vAir = v['air']!, quiz = v['quiz']!;
  double noise(double u) => (sin(u * 61 + s.T * 23) * sin(u * 27.3 - s.T * 17) + 0.6 * sin(u * 143 + s.T * 41) * sin(u * 9 + s.T * 5)) * 1.1;
  double wave(double u) {
    final p = (u * n - ph) * tau, saw = 0.72 * (sin(p) + sin(2 * p) / 2 + sin(3 * p) / 3 + sin(4 * p) / 4), w = sin(p) * (1 - vSaw) + saw * vSaw, st = sin(pi * u) * cos(s.T * 34);
    return vNoise * noise(u) + (1 - vNoise) * (w * (1 - vStr) + st * vStr);
  }

  // aria: puntini che si addensano e si diradano seguendo la linea
  if (vAir > 0.02) {
    for (final (u, y, z) in _grains) {
      final near = 1 - (y - 0.5).abs() * 1.5, push = wave(u) * live;
      final dx = vNoise * sin(z * 40 + s.T * (14 + z * 12)) * 26 * live + (1 - vNoise) * push * 30, dy = vNoise * cos(z * 90 + s.T * (13 + z * 9)) * 22 * live + vStr * push * 26 * near;
      final lit = clamp01(0.3 + 0.55 * near * live + 0.4 * push * (1 - vNoise));
      c.alpha = vAir * lit * 0.85;
      disc(c, 40 + u * 1000 + dx, cy - 440 + y * 880 + dy, 3.5 + 6 * lit, lit > 0.55 ? col : const Color(0xFF7C8AA3));
    }
  }
  c.alpha = 1 - quiz;

  // la linea protagonista
  if (quiz < 0.99) {
    P at(double u) {
      final e = sin((pi * min(1, min(u * 9, (1 - u) * 9))) / 2), x = 90 + u * 900, y = cy - amp * e * wave(u);
      if (vWrap < 0.01) return (x, y);
      final t = u * tau, z = 330 * (1 + 0.05 * s.any), g = ease(vWrap * 1.6 - u * 0.6); // si arrotola da sinistra a destra
      return (x + (cx + z * sin(3 * t + pi / 2 + s.T * 0.3) - x) * g, y + (cy - z * sin(2 * t) - y) * g);
    }

    c
      ..join = StrokeJoin.round
      ..cap = StrokeCap.round
      ..glow(col, 22 + 30 * s.any)
      ..begin();
    for (var i = 0; i <= 400; i++) {
      final (x, y) = at(i / 400);
      i > 0 ? c.lineTo(x, y) : c.moveTo(x, y);
    }
    c
      ..stroke = col
      ..width = 11
      ..doStroke()
      ..noGlow()
      ..stroke = rgba(255, 255, 255, .65)
      ..width = 3
      ..doStroke();
    if (vStr > 0.02) {
      // scia della corda: fin dove arriva mentre vibra
      c
        ..alpha = 0.3 * vStr * (1 - quiz)
        ..width = 4
        ..stroke = col;
      for (final h in const [1, 0.6, -0.6, -1]) {
        c.begin();
        for (var i = 0; i <= 60; i++) {
          final x = 90.0 + i * 15, y = cy - amp * h * sin((pi * i) / 60);
          i > 0 ? c.lineTo(x, y) : c.moveTo(x, y);
        }
        c.doStroke();
      }
      c.alpha = 1 - quiz;
    }
    final pin = max(vStr, 0.0) * (1 - vWrap); // fermi della corda
    if (pin > 0.02) {
      c.alpha = pin;
      disc(c, 90, cy, 17, const Color(0xFFCBD5E1));
      disc(c, 990, cy, 17, const Color(0xFFCBD5E1));
    }
  }
  c.alpha = 1;
  if (a['count'] != null) {
    // contatore delle vibrazioni
    c
      ..alpha = ease(s.t / 0.5) * (s.end - s.t < 0.5 ? ease((s.end - s.t) / 0.4) : 1)
      ..text('${(_n(a['count']) * ease(s.r * 1.5)).round()}', cx, cy - 330, 190 + 14 * s.any, w: 900)
      ..text(s.L(a['unit']), cx, cy + 330, 44, color: const Color(0xFFCBD5E1), w: 700)
      ..alpha = 1;
  }
  if (quiz <= 0.02) return;
  // domanda d'ascolto
  final right = (a['right'] as num?)?.toInt(), done = right != null, cycles = a['cycles'] as List?;
  for (var i = 0; i < 2; i++) {
    final cue = done ? null : s.cue(i), on = cue != null && s.t >= cue.at && s.t < cue.at + cue.d ? 1 - pow((s.t - cue.at) / cue.d, 2).toDouble() : 0.0, y = cy + (i > 0 ? 215 : -215), good = done && i == right, h = done ? ease(s.t * 1.8 - i * 0.4) : 0.0;
    c.alpha = quiz * (done && !good ? 0.6 : 1);
    final cl = good ? vGreen : i > 0 ? vSky : vAmber;
    box(c, 100, y - 170, 880, 340, 44, on > 0.02 ? rgba(255, 255, 255, .09) : rgba(22, 25, 34, .92), cl, 5 + on * 9);
    c.glow(cl, 60 * on);
    disc(c, 235, y, 80 * (1 + on * 0.14), cl);
    c
      ..noGlow()
      ..text('${i + 1}', 235, y + 4, 92, color: const Color(0xFF111827), w: 900)
      ..stroke = cl
      ..width = 9
      ..begin();
    for (var x = 0; x <= 560; x += 4) {
      final u = x / 560, e = min(1.0, min(u * 8, (1 - u) * 8)), m = done ? 88 * h : on * 26, f = done ? _n(cycles![i]) : 9.0, yy = y - m * e * (done ? sin(u * f * tau - s.T * f * 0.9) : noise(u));
      x > 0 ? c.lineTo(375.0 + x, yy) : c.moveTo(375.0 + x, yy);
    }
    c.doStroke();
  }
  final second = s.cue(1);
  if (!done && second != null) {
    // tempo per pensare
    final t0 = second.at + 1, z = clamp01((s.t - t0) / (s.end - 0.2 - t0));
    if (z > 0) {
      c
        ..alpha = quiz
        ..stroke = rgba(255, 255, 255, .16)
        ..width = 12
        ..begin()
        ..arc(cx, cy, 62)
        ..fill = vBg
        ..doFill()
        ..doStroke()
        ..stroke = vInk
        ..begin()
        ..arc(cx, cy, 62, -pi / 2, -pi / 2 + tau * (1 - z))
        ..doStroke()
        ..text('?', cx, cy + 4, 74, w: 900);
    }
  }
  c.alpha = 1;
}
