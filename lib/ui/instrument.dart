import 'dart:math';

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/music.dart';
import 'widgets.dart';

/// Strumento da suonare: tastiera, manico o fila di tasti. Scorre in orizzontale e porta da solo in vista la nota evidenziata.
class InstrumentView extends StatefulWidget {
  const InstrumentView({super.key, required this.instrument, required this.notes, required this.onPress, this.marks = const {}, this.disabled = const {}, this.previous, this.focus});
  final String instrument;
  final List<int> notes;
  final void Function(int midi) onPress;
  final Map<int, Mark> marks;

  /// Note visibili ma non proposte dalla domanda (fuori scala).
  final Set<int> disabled;
  final int? previous;

  /// Nota da tenere in vista; se manca, la prima evidenziata.
  final int? focus;

  @override
  State<InstrumentView> createState() => InstrumentViewState();
}

class InstrumentViewState extends State<InstrumentView> {
  final _scroll = ScrollController();
  int? _pressed;
  _Layout? _layout;
  double _view = 0;

  @override
  void didUpdateWidget(InstrumentView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    final moved = old.instrument != widget.instrument || old.notes.first != widget.notes.first || old.notes.length != widget.notes.length;
    if (moved || _target(old) != _target(widget)) _reveal(jump: moved);
  }

  @override
  void initState() {
    super.initState();
    _reveal(jump: true);
  }

  static int? _target(InstrumentView w) {
    if (w.focus != null) return w.focus;
    for (final m in const [Mark.hint, Mark.correct, Mark.root]) {
      final l = [for (final e in w.marks.entries) if (e.value == m) e.key];
      if (l.isNotEmpty) return l.reduce(min);
    }
    return w.previous;
  }

  void _reveal({required bool jump}) => WidgetsBinding.instance.addPostFrameCallback((_) {
        final layout = _layout;
        if (!mounted || !_scroll.hasClients || layout == null) return;
        final target = _target(widget), offset = _scroll.offset;
        final spots = target == null ? [layout.home] : layout.centers(target);
        if (spots.isEmpty) return;
        if (target != null && spots.any((x) => x - 24 >= offset && x + 24 <= offset + _view)) return; // già in vista
        final middle = offset + _view / 2, x = spots.reduce((a, b) => (a - middle).abs() <= (b - middle).abs() ? a : b);
        final to = (target == null ? x : x - _view / 2).clamp(0.0, _scroll.position.maxScrollExtent);
        jump ? _scroll.jumpTo(to) : _scroll.animateTo(to, duration: const Duration(milliseconds: 260), curve: Curves.easeOut);
      });

  /// Usato dai test: la nota è davvero visibile adesso?
  @visibleForTesting
  bool isVisible(int midi) => _layout!.centers(midi).any((x) => x - 16 >= _scroll.offset && x + 16 <= _scroll.offset + _view);

  void _press(int midi) {
    setState(() => _pressed = midi);
    Future<void>.delayed(const Duration(milliseconds: 150), () {
      if (mounted) setState(() => _pressed = null);
    });
    widget.onPress(midi);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _view = box.maxWidth;
        final layout = _layout = _Layout.of(widget, box.maxWidth);
        return SizedBox(
          height: layout.height,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(children: [
              SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: layout.width,
                  height: layout.height,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _BodyPainter(layout, widget.instrument)))),
                    for (final k in layout.keys)
                      Positioned.fromRect(
                          rect: k.rect,
                          child: _Key(
                              spot: k, layout: layout, mark: widget.marks[k.midi], pressed: _pressed == k.midi, previous: widget.previous == k.midi, disabled: widget.disabled.contains(k.midi),
                              faded: k.kind == _Kind.cell && (k.midi < widget.notes.first || k.midi > widget.notes.last), onTap: () => _press(k.midi))),
                  ]),
                ),
              ),
              if (layout.width > box.maxWidth + 1) _Edges(_scroll),
            ]),
          ),
        );
      });
}

/// Ombra ai bordi: dice che lo strumento continua.
class _Edges extends StatelessWidget {
  const _Edges(this.scroll);
  final ScrollController scroll;
  @override
  Widget build(BuildContext context) => Positioned.fill(
      child: IgnorePointer(
          child: AnimatedBuilder(
              animation: scroll,
              builder: (_, _) {
                final p = scroll.hasClients && scroll.position.hasContentDimensions ? scroll.position : null;
                Widget side(bool left, bool on) => Align(
                    alignment: left ? Alignment.centerLeft : Alignment.centerRight,
                    child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 150),
                        opacity: on ? 1 : 0,
                        child: Container(
                            width: 30,
                            decoration: BoxDecoration(gradient: LinearGradient(begin: left ? Alignment.centerLeft : Alignment.centerRight, end: left ? Alignment.centerRight : Alignment.centerLeft, colors: const [Color(0xCC000000), Color(0x00000000)])),
                            child: Icon(left ? Icons.chevron_left : Icons.chevron_right, color: Colors.white, size: 22))));
                return Stack(children: [side(true, p != null && p.pixels > 4), side(false, p == null || p.pixels < p.maxScrollExtent - 4)]);
              })));
}

enum _Kind { white, black, cell, round, valve, harp, bar }

class _Spot {
  const _Spot(this.midi, this.rect, this.kind, {this.open = false, this.wire = 0, this.index = 0});
  final int midi, index;
  final Rect rect;
  final _Kind kind;
  final bool open;
  final double wire;
}

class _Layout {
  _Layout(this.width, this.height, this.keys, {this.home = 0});
  final double width, height;

  /// Dove si apre lo strumento quando non c'è niente di evidenziato.
  final double home;
  final List<_Spot> keys;
  List<double> centers(int midi) => [for (final k in keys) if (k.midi == midi) k.rect.center.dx];

  factory _Layout.of(InstrumentView w, double view) {
    final id = w.instrument, family = instruments[id]!.family, notes = w.notes;
    switch (family) {
      case 'keys':
        final whites = [for (final m in notes) if (!isBlack(m)) m].length, width = max(view, whites * 40.0), ww = width / whites, bw = ww * 0.66, keys = <_Spot>[];
        var i = 0;
        for (final m in notes) {
          if (!isBlack(m)) keys.add(_Spot(m, Rect.fromLTWH(i++ * ww, 12, ww, 196), _Kind.white));
        }
        i = 0;
        for (final m in notes) {
          if (isBlack(m)) {
            keys.add(_Spot(m, Rect.fromLTWH((i * ww - bw / 2).clamp(0, width - bw), 12, bw, 118), _Kind.black));
          } else {
            i++;
          }
        }
        return _Layout(width, 216, keys);
      case 'fretted' || 'bowed':
        final bowed = family == 'bowed', open = Strings.open(id), cols = bowed ? 7 : 12, n = open.length;
        const pad = 10.0, first = 60.0;
        final top = bowed ? 12.0 : 34.0, row = n > 6 ? 40.0 : 44.0, width = max(view, 2 * pad + first + cols * (bowed ? 54.0 : 56.0)), cw = (width - 2 * pad - first) / cols, keys = <_Spot>[];
        for (var s = 0; s < n; s++) {
          final y = top + (n - 1 - s) * row, wire = (bowed ? 1.3 : 1.2) + (n - 1 - s) * (id == 'bass' ? 0.8 : bowed ? 0.4 : 0.35);
          for (var f = 0; f <= cols; f++) {
            keys.add(_Spot(open[s] + f, Rect.fromLTWH(f == 0 ? pad : pad + first + (f - 1) * cw, y, f == 0 ? first : cw, row), _Kind.cell, open: f == 0, wire: wire, index: f));
          }
        }
        final playable = [for (final k in keys) if (k.midi >= notes.first && k.midi <= notes.last) k.rect.left];
        return _Layout(width, top + n * row + (bowed ? 12 : 28), keys, home: playable.isEmpty ? 0 : max(0, playable.reduce(min) - 12));
      case 'harp':
        const pad = 14.0;
        final width = max(view, 2 * pad + notes.length * 34.0), cw = (width - 2 * pad) / notes.length;
        return _Layout(width, 250, [
          for (final (i, m) in notes.indexed)
            () {
              final h = 236 * (0.96 - i / max(1, notes.length - 1) * 0.46);
              return _Spot(m, Rect.fromLTWH(pad + i * cw, 250 - h, cw, h), _Kind.harp, index: i);
            }(),
        ]);
      case 'bars':
        const pad = 10.0, gap = 5.0;
        final width = max(view, 2 * pad + notes.length * 42.0), cw = (width - 2 * pad + gap) / notes.length;
        return _Layout(width, 230, [
          for (final (i, m) in notes.indexed)
            () {
              final h = 200 * (0.98 - i / max(1, notes.length - 1) * 0.34);
              return _Spot(m, Rect.fromLTWH(pad + i * cw, (224 - h) / 2, cw - gap, h), _Kind.bar);
            }(),
        ]);
      default: // fiati
        final valve = id == 'trumpet', head = id == 'flute' ? 72.0 : 62.0, tail = id == 'flute' ? 24.0 : id == 'clarinet' ? 58.0 : 82.0;
        final width = max(view, head + tail + notes.length * 46.0), cw = (width - head - tail) / notes.length, size = min(cw - 3, 46.0);
        return _Layout(width, 164, [
          for (final (i, m) in notes.indexed)
            valve
                ? _Spot(m, Rect.fromLTWH(head + i * cw + 1.5, 16, cw - 3, 128), _Kind.valve)
                : _Spot(m, Rect.fromCenter(center: Offset(head + (i + 0.5) * cw, isBlack(m) ? 60 : 84), width: size, height: isBlack(m) ? size - 4 : size), _Kind.round),
        ]);
    }
  }
}

LinearGradient _v(List<int> colors, [List<double>? stops]) => LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [for (final x in colors) Color(x)], stops: stops);

class _BodyPainter extends CustomPainter {
  _BodyPainter(this.layout, this.id);
  final _Layout layout;
  final String id;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    void fill(Rect r, Gradient g, [double radius = 0]) => canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), Paint()..shader = g.createShader(r));
    void shape(List<Offset> pts, Gradient g) {
      final p = Path()..addPolygon(pts, true);
      canvas.drawPath(p, Paint()..shader = g.createShader(p.getBounds()));
    }

    switch (instruments[id]!.family) {
      case 'keys':
        fill(all, id == 'organ' ? _v(const [0xFF5B3A1E, 0xFF2B1A0C]) : _v(const [0xFF1E293B, 0xFF0B0D12]));
        if (id == 'organ') {
          var x = 0.0;
          for (var i = 0; x < size.width; i++) {
            const parts = [(26.0, 0xFF7C4A21), (12.0, 0xFFE7D3B1), (12.0, 0xFF991B1B), (12.0, 0xFF111827)];
            final (w, col) = parts[i % 4];
            canvas.drawRect(Rect.fromLTWH(x, 0, w, 10), Paint()..color = Color(col));
            x += w;
          }
        } else {
          canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 9), Paint()..color = const Color(0xFF991B1B));
        }
      case 'fretted' || 'bowed':
        final (colors, edge) = switch (id) {
          'bass' => (const [0xFF4A2F1D, 0xFF38220F, 0xFF4A2F1D], 0xFF7C4A21),
          'ukulele' => (const [0xFFA86A3A, 0xFF8A5228, 0xFFA86A3A], 0xFFD19A5B),
          'violin' => (const [0xFF17171C, 0xFF0D0D11, 0xFF17171C], 0xFF78350F),
          'cello' => (const [0xFF221A18, 0xFF120D0C, 0xFF221A18], 0xFF92400E),
          _ => (const [0xFF3B2314, 0xFF2A180D, 0xFF3B2314], 0xFF5C3822),
        };
        fill(all, _v(colors), 12);
        canvas.drawRRect(RRect.fromRectAndRadius(all.deflate(1), const Radius.circular(12)), Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Color(edge));
        final cells = layout.keys, bowed = instruments[id]!.family == 'bowed';
        final top = cells.map((k) => k.rect.top).reduce(min), bottom = cells.map((k) => k.rect.bottom).reduce(max), row = cells.where((k) => k.rect.top == top);
        const roman = ['0', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X', 'XI', 'XII'];
        for (final k in row) {
          if (k.open) canvas.drawRect(Rect.fromLTRB(k.rect.left, top, k.rect.right, bottom), Paint()..color = bowed ? const Color(0x1AD97706) : const Color(0x52000000));
          final x = k.rect.right;
          canvas.drawRect(Rect.fromLTRB(x - (k.open ? 6 : bowed ? 1 : 3), top, x, bottom), Paint()..color = k.open ? (bowed ? const Color(0xFFD97706) : const Color(0xFFF8FAFC)) : bowed ? const Color(0x4094A3B8) : const Color(0xFFCBD5E1));
          if (bowed) continue;
          final tp = TextPainter(
              text: TextSpan(text: roman[k.index], style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w700, color: k.open ? const Color(0xFFFBBF24) : id == 'ukulele' ? const Color(0xFFFFF7ED) : const Color(0xFFD6C3B3))),
              textDirection: TextDirection.ltr)
            ..layout();
          tp.paint(canvas, Offset(k.rect.center.dx - tp.width / 2, 12));
          tp.dispose();
          for (final dx in const {3: [0.0], 5: [0.0], 7: [0.0], 9: [0.0], 12: [-8.0, 8.0]}[k.index] ?? const <double>[]) {
            canvas.drawCircle(Offset(k.rect.center.dx + dx, bottom + 14), 4.5, Paint()..color = const Color(0xFFE2E8F0));
          }
        }
        for (final k in cells.where((k) => k.open)) {
          final wire = switch (id) { 'violin' => const [Color(0xFFFDE68A), Color(0xFFD97706)], 'ukulele' => const [Color(0xFFFFFFFF), Color(0xFFDBEAFE)], _ => const [Color(0xFFE2E8F0), Color(0xFF94A3B8)] };
          final r = Rect.fromLTWH(10, k.rect.center.dy - k.wire / 2, size.width - 20, k.wire);
          canvas.drawRect(r.translate(0, 1.5), Paint()..color = const Color(0x99000000));
          canvas.drawRect(r, Paint()..shader = LinearGradient(colors: wire).createShader(r));
        }
      case 'harp':
        fill(all, _v(const [0xFF14171F, 0xFF14171F]), 14);
        fill(Rect.fromLTWH(0, size.height - 28, size.width, 28), _v(const [0xFFD9A65A, 0xFF7C4A21], const [0, 0.12]));
        shape([Offset.zero, Offset(size.width, 0), Offset(size.width, size.height * 0.5), Offset(size.width, size.height * 0.46), const Offset(0, 8)], _v(const [0xFFB7791F, 0xFF7C4A21]));
      case 'bars':
        fill(all, _v(const [0xFF14171F, 0xFF0B0D12]), 12);
      default:
        final a = layout.keys.first.rect.left - 8, b = layout.keys.last.rect.right + 8, dark = _v(const [0xFF3F3F46, 0xFF09090B]);
        const gold = RadialGradient(center: Alignment.centerRight, radius: 1, colors: [Color(0xFF6B4208), Color(0xFFD99A2B), Color(0xFFFDE68A)], stops: [0.3, 0.6, 1]);
        switch (id) {
          case 'flute':
            fill(Rect.fromLTWH(1, 22, size.width - 2, 112), _v(const [0xFF94A3B8, 0xFFF1F5F9, 0xFFCBD5E1, 0xFF64748B], const [0, 0.32, 0.65, 1]), 56);
            canvas.drawOval(Rect.fromCenter(center: const Offset(44, 78), width: 40, height: 26), Paint()..color = const Color(0xFFE2E8F0));
            canvas.drawOval(Rect.fromCenter(center: const Offset(44, 78), width: 33, height: 19), Paint()..color = const Color(0xFF0F172A));
          case 'clarinet':
            shape([const Offset(2, 84), Offset(a, 56), Offset(a, 104), const Offset(2, 94)], dark);
            fill(Rect.fromLTRB(a, 52, b, 108), _v(const [0xFF3F3F46, 0xFF18181B, 0xFF09090B, 0xFF27272A], const [0, 0.3, 0.7, 1]));
            shape([Offset(b, 52), Offset(size.width - 6, 24), Offset(size.width - 6, 136), Offset(b, 108)], dark);
            canvas.drawRect(Rect.fromLTRB(size.width - 6, 24, size.width, 136), Paint()..color = const Color(0xFFCBD5E1));
          case 'sax':
            shape([const Offset(2, 86), Offset(a, 58), Offset(a, 106), const Offset(2, 96)], dark);
            fill(Rect.fromLTRB(a, 48, b, 114), _v(const [0xFFFDE68A, 0xFFD99A2B, 0xFF92600F, 0xFFD6A138], const [0, 0.3, 0.7, 1]));
            shape([Offset(b, 48), Offset(size.width - 2, 12), Offset(size.width - 2, 152), Offset(b, 114)], gold);
          default:
            shape([const Offset(4, 92), const Offset(18, 106), Offset(a, 106), Offset(a, 120), const Offset(18, 120), const Offset(4, 134)], _v(const [0xFFFFFFFF, 0xFF94A3B8]));
            fill(Rect.fromLTRB(a, 106, b, 122), _v(const [0xFFFEF3C7, 0xFFE0AB3A, 0xFFA36A12], const [0, 0.4, 1]));
            shape([Offset(b, 104), Offset(b + 40, 88), Offset(size.width - 2, 44), Offset(size.width - 2, 160), Offset(b + 40, 138), Offset(b, 124)], gold);
        }
    }
  }

  @override
  bool shouldRepaint(_BodyPainter old) => old.id != id || old.layout.width != layout.width || old.layout.keys.length != layout.keys.length || old.layout.keys.first.midi != layout.keys.first.midi;
}

const _markColors = {
  Mark.root: ([0xFFFDE68A, 0xFFF59E0B], 0xFF111827),
  Mark.correct: ([0xFF86EFAC, 0xFF22C55E], 0xFF052E16),
  Mark.wrong: ([0xFFEF4444, 0xFFDC2626], 0xFFFFFFFF),
  Mark.hint: ([0xFFFEF08A, 0xFFFACC15], 0xFF111827),
};
const _markNames = {Mark.root: 'evidenziata', Mark.correct: 'giusta', Mark.wrong: 'sbagliata', Mark.hint: 'risposta corretta'};

class _Key extends StatelessWidget {
  const _Key({required this.spot, required this.layout, required this.mark, required this.pressed, required this.previous, required this.disabled, required this.faded, required this.onTap});
  final _Spot spot;
  final _Layout layout;
  final Mark? mark;
  final bool pressed, previous, disabled, faded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = mark == null ? null : _markColors[mark], sharp = isBlack(spot.midi), cell = spot.kind == _Kind.cell, harp = spot.kind == _Kind.harp;
    Widget label(Color color, double size) => FittedBox(fit: BoxFit.scaleDown, child: Text(midiName(spot.midi), maxLines: 1, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: m == null ? color : Color(m.$2))));
    final glow = m == null ? const <BoxShadow>[] : [BoxShadow(color: Color(m.$1.last).withValues(alpha: 0.6), blurRadius: 14)];
    final dashed = previous && mark == null;
    Widget pill() => AnimatedScale(
        duration: const Duration(milliseconds: 90),
        scale: pressed ? 0.9 : mark == Mark.root ? 1.1 : 1,
        child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(
                color: m == null ? const Color(0xE60F172A) : Color(m.$1.last), borderRadius: BorderRadius.circular(20), border: Border.all(width: dashed ? 2.5 : 1, color: dashed ? const Color(0xFFA5B4FC) : const Color(0x7394A3B8)), boxShadow: glow),
            child: label(const Color(0xFFF8FAFC), 12)));

    final Widget body;
    switch (spot.kind) {
      case _Kind.cell:
        body = Center(child: Padding(padding: EdgeInsets.only(right: spot.open ? 6 : 3, left: 1), child: pill()));
      case _Kind.harp:
        final base = pc(spot.midi) == 0 ? const Color(0xFFEF4444) : pc(spot.midi) == 5 ? const Color(0xFF60A5FA) : const Color(0xFFFFF7E6);
        body = Stack(alignment: Alignment.bottomCenter, children: [
          AnimatedSlide(
              duration: const Duration(milliseconds: 60),
              offset: Offset(pressed ? 0.12 : 0, 0),
              child: Center(child: Container(width: m != null ? 5 : sharp ? 2 : 3, decoration: BoxDecoration(color: m == null ? base.withValues(alpha: sharp ? 0.55 : 1) : Color(m.$1.last), boxShadow: glow)))),
          Padding(padding: EdgeInsets.only(bottom: sharp ? 44 : 8), child: pill()),
        ]);
      default:
        final (colors, edge, text) = switch (spot.kind) {
          _Kind.white => (const [0xFFFFFFFF, 0xFFF8FAFC, 0xFFE2E8F0], 0xFF94A3B8, 0xFF374151),
          _Kind.black => (const [0xFF334155, 0xFF1E293B, 0xFF0F172A], 0xFF020617, 0xFFE2E8F0),
          _Kind.bar => sharp ? (const [0xFF78350F, 0xFF451A03], 0xFF451A03, 0xFFFEF3C7) : (const [0xFFB45309, 0xFF78350F], 0xFF451A03, 0xFFFEF3C7),
          _Kind.valve => sharp ? (const [0xFFFDE68A, 0xFFD99A2B, 0xFF92600F], 0xFF7A4C08, 0xFF1C1206) : (const [0xFFFFFBEB, 0xFFFCD34D, 0xFFB27A16], 0xFF7A4C08, 0xFF1C1206),
          _ => sharp ? (const [0xFFE2E8F0, 0xFF94A3B8], 0xFF334155, 0xFF0F172A) : (const [0xFFFFFFFF, 0xFFCBD5E1], 0xFF334155, 0xFF0F172A),
        };
        final round = spot.kind == _Kind.round, piano = spot.kind == _Kind.white || spot.kind == _Kind.black;
        final radius = round ? BorderRadius.circular(40) : piano ? const BorderRadius.vertical(bottom: Radius.circular(7)) : BorderRadius.circular(8);
        final valves = spot.kind == _Kind.valve ? _valves(spot.midi) : null;
        body = Padding(
          padding: EdgeInsets.fromLTRB(piano ? 0.5 : 0, pressed && !round ? 4 : 0, piano ? 0.5 : 0, pressed || round ? 0 : 4),
          child: Container(
            alignment: round ? Alignment.center : Alignment.bottomCenter,
            padding: EdgeInsets.fromLTRB(1, 0, 1, round ? 0 : 8),
            decoration: BoxDecoration(
                gradient: _v(m?.$1 ?? colors), borderRadius: radius, border: Border.all(width: dashed ? 3 : 1, color: dashed ? const Color(0xFF818CF8) : Color(edge)), boxShadow: [if (!pressed && !round) BoxShadow(color: Color(edge), offset: const Offset(0, 4)), ...glow]),
            child: valves == null
                ? label(Color(text), spot.kind == _Kind.black ? 11 : 12)
                : Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      for (final n in const ['1', '2', '3'])
                        Container(
                            width: 8,
                            height: 34,
                            margin: EdgeInsets.fromLTRB(1.5, valves.contains(n) ? 20 : 0, 1.5, valves.contains(n) ? 0 : 20),
                            decoration: BoxDecoration(gradient: valves.contains(n) ? _v(const [0xFF1E293B, 0xFF475569], const [0.2, 0.2]) : _v(const [0xFFFFFFFF, 0xFF94A3B8], const [0.2, 0.2]), borderRadius: BorderRadius.circular(3), border: Border.all(color: const Color(0xFF0F172A)))),
                    ]),
                    const SizedBox(height: 6),
                    label(Color(text), 12),
                  ]),
          ),
        );
    }
    return Semantics(
      button: true,
      enabled: !disabled,
      label: midiName(spot.midi),
      value: mark == null ? null : tr(_markNames[mark]!),
      onTap: disabled ? null : onTap,
      excludeSemantics: true,
      child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: disabled ? null : onTap,
          child: (disabled || faded) && mark == null ? Opacity(opacity: cell || harp ? 0.3 : 0.4, child: body) : body),
    );
  }

  static String _valves(int midi) {
    final l = data['valves'] as List, i = midi + 2 - 54;
    return i >= 0 && i < l.length ? l[i] as String : '';
  }
}
