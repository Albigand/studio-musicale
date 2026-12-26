import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Pennello con le stesse regole del Canvas dei browser: i disegni delle lezioni sono tradotti riga per riga dal sito.
class Pen {
  Pen(this.canvas);
  final Canvas canvas;
  final _saved = <_State>[];
  var _s = _State();
  Path _path = Path();

  double get alpha => _s.alpha;
  set alpha(double v) => _s.alpha = v.clamp(0.0, 1.0);

  /// [Color] oppure [Grad].
  set fill(Object v) => _s.fill = v;
  set stroke(Object v) => _s.stroke = v;
  set width(double v) => _s.width = v;
  set cap(StrokeCap v) => _s.cap = v;
  set join(StrokeJoin v) => _s.join = v;
  void dash([List<double>? d, double offset = 0]) {
    _s.dash = d;
    _s.dashOffset = offset;
  }

  void glow(Color color, double r) {
    _s.glowColor = color;
    _s.glow = r;
  }

  void noGlow() => _s.glow = 0;

  void save() {
    canvas.save();
    _saved.add(_s.copy());
  }

  void restore() {
    canvas.restore();
    _s = _saved.removeLast();
  }

  /// Disegna [body] su un foglio a parte e lo posa con trasparenza [alpha].
  void layer(double alpha, BlendMode mode, void Function() body) {
    final old = _s;
    canvas.saveLayer(null, Paint()
      ..color = Color.fromRGBO(0, 0, 0, alpha)
      ..blendMode = mode);
    _s = _State();
    body();
    _s = old;
    canvas.restore();
  }

  void translate(double x, double y) => canvas.translate(x, y);
  void scale(double x, double y) {
    canvas.scale(x == 0 ? 1e-6 : x, y == 0 ? 1e-6 : y);
    _s.k *= max(x.abs(), 1e-6);
  }

  void rotate(double a) => canvas.rotate(a);
  void clip(double x, double y, double w, double h) => canvas.clipRect(Rect.fromLTWH(x, y, w, h));

  void begin() => _path = Path();
  void moveTo(double x, double y) => _path.moveTo(x, y);
  void lineTo(double x, double y) => _path.lineTo(x, y);
  void curveTo(double a, double b, double c, double d, double e, double f) => _path.cubicTo(a, b, c, d, e, f);
  void close() => _path.close();
  void arc(double x, double y, double r, [double from = 0, double? to]) {
    final rect = Rect.fromCircle(center: Offset(x, y), radius: r);
    to == null ? _path.addOval(rect) : _path.arcTo(rect, from, to - from, false);
  }

  void oval(double rx, double ry) => _path.addOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2));

  /// [r] = raggio unico oppure i quattro angoli [alto sx, alto dx, basso dx, basso sx].
  void roundRect(double x, double y, double w, double h, Object r) {
    final l = r is List<double> ? r : List.filled(4, (r as num).toDouble());
    _path.addRRect(RRect.fromLTRBAndCorners(x, y, x + w, y + h, topLeft: Radius.circular(l[0]), topRight: Radius.circular(l[1]), bottomRight: Radius.circular(l[2]), bottomLeft: Radius.circular(l[3])));
  }

  void doFill() => _draw(_path, _s.fill, Paint());
  void doStroke() => _draw(
      _s.dash == null ? _path : _dashed(_path, _s.dash!, _s.dashOffset),
      _s.stroke,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _s.width
        ..strokeCap = _s.cap
        ..strokeJoin = _s.join);

  void _draw(Path p, Object style, Paint paint) {
    final a = _s.alpha * (style is Color ? style.a : 1);
    if (a <= 0) return;
    if (_s.glow > 0.3) {
      final g = Paint()
        ..style = paint.style
        ..strokeWidth = paint.strokeWidth
        ..strokeCap = paint.strokeCap
        ..strokeJoin = paint.strokeJoin
        ..color = _s.glowColor.withValues(alpha: _s.glowColor.a * a)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, _s.glow / 2 / _s.k);
      canvas.drawPath(p, g);
    }
    if (style is Color) {
      paint.color = style.withValues(alpha: a);
    } else {
      paint
        ..color = Color.fromRGBO(0, 0, 0, a)
        ..shader = (style as Grad).shader();
    }
    canvas.drawPath(p, paint);
  }

  static Path _dashed(Path src, List<double> d, double offset) {
    final out = Path(), period = d[0] + d[1];
    for (final m in src.computeMetrics()) {
      for (var at = -(offset % period); at < m.length; at += period) {
        if (at + d[0] > 0) out.addPath(m.extractPath(max(0, at), min(m.length, at + d[0])), Offset.zero);
      }
    }
    return out;
  }

  // ---- testo: stesso centro verticale del Canvas («middle»), anche quando ♯ e ♭ vengono da un altro carattere

  static final _texts = <(String, double, int, int, double, double), TextPainter>{};
  static TextPainter _painter(String t, double px, int weight, Color color, double spacing, double glow, Color glowColor) {
    final key = (t, px, weight, color.toARGB32(), spacing, glow > 0.3 ? glow : 0.0);
    // ponytail: memoria svuotata tutta insieme quando è piena; LRU se mai si vedesse uno scatto
    if (_texts.length > 500) {
      for (final p in _texts.values) {
        p.dispose();
      }
      _texts.clear();
    }
    return _texts[key] ??= TextPainter(
        textDirection: TextDirection.ltr,
        strutStyle: StrutStyle(fontFamily: 'Inter', fontSize: px, forceStrutHeight: true),
        text: TextSpan(
            text: t,
            style: TextStyle(
                fontFamily: 'Inter',
                fontSize: px,
                fontWeight: FontWeight.values[weight ~/ 100 - 1],
                letterSpacing: spacing,
                color: color,
                shadows: glow > 0.3 ? [Shadow(color: glowColor.withValues(alpha: glowColor.a * color.a), blurRadius: max(0, glow / 2 - 0.5) / 0.57735)] : null)))
      ..layout();
  }

  static double measure(String t, double px, int weight, [double spacing = 0]) => _painter(t, px, weight, const Color(0xFFFFFFFF), spacing, 0, const Color(0xFFFFFFFF)).width;

  void text(String t, double x, double y, double px, {Color color = const Color(0xFFF3F4F6), int w = 800, TextAlign align = TextAlign.center, double spacing = 0}) {
    if (px < 1 || t.isEmpty || _s.alpha <= 0) return;
    // mezzo punto di arrotondamento: le scritte che pulsano non riempiono la memoria
    final size = (px * 2).round() / 2;
    final p = _painter(t, size, w, color.withValues(alpha: color.a * _s.alpha), spacing, _s.glow, _s.glowColor);
    p.paint(canvas, Offset(align == TextAlign.center ? x - p.width / 2 : x, y - p.height / 2));
  }
}

class _State {
  double alpha = 1, width = 1, glow = 0, dashOffset = 0, k = 1;
  Object fill = const Color(0xFF000000), stroke = const Color(0xFF000000);
  StrokeCap cap = StrokeCap.butt;
  StrokeJoin join = StrokeJoin.miter;
  Color glowColor = const Color(0x00000000);
  List<double>? dash;
  _State copy() => _State()
    ..alpha = alpha
    ..width = width
    ..glow = glow
    ..dashOffset = dashOffset
    ..k = k
    ..fill = fill
    ..stroke = stroke
    ..cap = cap
    ..join = join
    ..glowColor = glowColor
    ..dash = dash;
}

/// Sfumatura con i colori mescolati come nei browser (senza premoltiplicare la trasparenza).
class Grad {
  Grad.linear(double x0, double y0, double x1, double y1, this.stops) : _from = Offset(x0, y0), _to = Offset(x1, y1), _r0 = 0, _r1 = -1;
  Grad.radial(double x0, double y0, this._r0, double x1, double y1, this._r1, this.stops) : _from = Offset(x0, y0), _to = Offset(x1, y1);
  final Offset _from, _to;
  final double _r0, _r1;
  final List<(double, Color)> stops;

  ui.Shader shader() {
    final at = <double>[], colors = <Color>[];
    for (final (i, (p, c)) in stops.indexed) {
      if (i > 0 && stops[i - 1].$2.a != c.a) {
        final (q, b) = stops[i - 1];
        for (var k = 1; k < 5; k++) {
          double mix(double x, double y) => x + (y - x) * k / 5;
          at.add(mix(q, p));
          colors.add(Color.from(alpha: mix(b.a, c.a), red: mix(b.r, c.r), green: mix(b.g, c.g), blue: mix(b.b, c.b)));
        }
      }
      at.add(p);
      colors.add(c);
    }
    if (_r1 < 0) return ui.Gradient.linear(_from, _to == _from ? _to + const Offset(0.01, 0) : _to, colors, at);
    final r = max(_r1, 0.01);
    if (_from == _to) return ui.Gradient.radial(_to, r, colors, [for (final t in at) (_r0 + t * (_r1 - _r0)) / r]);
    return ui.Gradient.radial(_to, r, colors, at, TileMode.clamp, null, _from);
  }
}
