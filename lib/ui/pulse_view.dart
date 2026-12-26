import 'dart:math';

import 'package:flutter/material.dart';

import '../audio/pulse.dart';
import '../audio/synth.dart';
import '../core/i18n.dart';
import '../core/music.dart';
import '../features/metro.dart';
import '../features/pulse.dart';
import 'exercise_view.dart';
import 'metro_page.dart';
import 'rhythm_view.dart' show boardColor, drawLabel, onCircle, stepAngle;
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

class PulseView extends StatelessWidget {
  const PulseView(this.e, {super.key, required this.header});
  final PulseExercise e;
  final Widget header;

  @override
  Widget build(BuildContext context) {
    final free = e.level == null, song = e.sub == PulseSub.song, w = MediaQuery.sizeOf(context).width - 24;
    return TopBottom(top: [
      header,
      const SizedBox(height: 10),
      if (free) ...[
        Pills<PulseSub>(
            color: indigo,
            label: 'Tappe dell\'esperimento',
            items: const {PulseSub.beat: '1 · Battito', PulseSub.poly: '2 · Intervallo', PulseSub.chord: '3 · Accordo', PulseSub.song: '4 · Canzone', PulseSub.quiz: 'Sfida'},
            value: e.sub,
            onPick: e.setSub),
        const SizedBox(height: 10),
      ],
      Feedback2(e.tone, e.message),
      const SizedBox(height: 10),
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        PrimaryButton(e.playLabel, icon: e.playing ? Icons.stop : Icons.play_arrow, onTap: e.play, busy: e.busy),
        SecondaryButton(e.nextLabel, icon: Icons.chevron_right, highlight: e.answered, onTap: () => e.next(byButton: true)),
      ]),
      const SizedBox(height: 10),
      if (e.sub == PulseSub.poly || e.sub == PulseSub.chord) ...[
        Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
          if (e.sub == PulseSub.poly)
            for (final x in PulseExercise.ratioList) Pill('${x.r[1]}:${x.r[0]} ${tr(x.interval)}', raw: true, on: x.id == e.ratio.id, onTap: () => e.pick(ratio: x))
          else
            for (final x in PulseExercise.chordList) Pill('${x.r.join(':')} ${tr(x.name)}', raw: true, on: x.id == e.chord.id, onTap: () => e.pick(chord: x)),
        ]),
        const SizedBox(height: 10),
      ],
      Frames(
          on: e.playing,
          builder: (context) {
            final heard = e.heard, low = heard?.low ?? e.low, text = e.readout(low);
            return Column(children: [
              Semantics(
                  image: true,
                  label: tr('Il ritmo disegnato su un cerchio e la sua velocità sul righello'),
                  child: ClipRRect(borderRadius: BorderRadius.circular(20), child: CustomPaint(size: Size(w, min(w * 0.95, 380)), painter: _PulsePainter(e, low, heard)))),
              const SizedBox(height: 10),
              FittedBox(child: T(text.big, size: 36, weight: FontWeight.w900, color: context.c.accent)),
              T(text.small, size: 13, weight: FontWeight.w600, color: context.c.secondary, align: TextAlign.center),
              if (text.notes.isNotEmpty) Text(text.notes, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: context.c.primary)),
              const SizedBox(height: 6),
              // altezza riservata: i testi cambiano mentre si accelera
              ConstrainedBox(constraints: BoxConstraints(minHeight: MediaQuery.textScalerOf(context).scale(13) * 5.5), child: T(text.text, size: 13, color: context.c.secondary, align: TextAlign.center)),
              if (!song && !e.hidden)
                Semantics(
                    label: tr('Velocità: da 1 a 1000 colpi al secondo (60 – 60.000 BPM)'),
                    child: Slider(value: (log(e.gliding ? low : e.low) / ln10).clamp(0, 3), max: 3, onChanged: (v) => e.setLow(pow(10, v).toDouble()), semanticFormatterCallback: (_) => text.big)),
            ]);
          }),
      if (!song && !e.hidden) ...[
        Row(children: [
          Expanded(child: SecondaryButton('Rallenta', icon: Icons.fast_rewind, onTap: e.slower)),
          const SizedBox(width: 8),
          Expanded(child: SecondaryButton('Accelera', icon: Icons.fast_forward, onTap: e.faster)),
        ]),
        const SizedBox(height: 8),
        Pills<bool>(label: 'Unità di misura della velocità', items: const {false: 'Colpi al secondo', true: 'BPM'}, value: e.bpm, onPick: (v) {
          e.bpm = v;
          e.refresh();
        }),
      ],
      if (song) ...[
        Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [for (final (i, n) in const ['Cassa', 'Basso', 'Accordi', 'Melodia'].indexed) Pill(n, on: e.layers[i], onTap: () => e.toggleLayer(i))]),
        const SizedBox(height: 10),
        LabeledSlider(name: 'Rallenta le note fino a farle tornare ritmo →', label: tr('Rallenta le note fino a farle tornare ritmo →'), value: log(e.songDiv) / ln2, min: 0, max: 6.5, onChanged: (v) => e.setDiv(pow(2, v).toDouble())),
      ],
    ], bottom: [
      if (e.sub == PulseSub.quiz)
        ChoiceGrid(minWidth: 140, children: [for (final x in e.options) ChoiceCard(title: x.interval, sub: '${x.r[1]} colpi contro ${x.r[0]}', mark: e.choices[x.id], onTap: () => e.guess(x))]),
      const SizedBox(height: 10),
      if (!song && !e.hidden) Center(child: SecondaryButton('Confronta col pianoforte', icon: Icons.piano, onTap: e.compareWithPiano)),
      if (free && (e.sub == PulseSub.poly || e.sub == PulseSub.chord) && e.ratios.length <= 3) ...[
        const SizedBox(height: 8),
        Center(
            child: SecondaryButton('Usa questa poliritmia come metronomo', icon: Icons.timer_outlined, onTap: () {
          e.stop();
          metro.usePoly(e.ratios);
          openPage(context, const MetroPage());
        })),
      ],
    ]);
  }
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.e, this.low, this.heard);
  final PulseExercise e;
  final double low;
  final ({double low, double phase, double song})? heard;
  static const _ruler = 64.0;

  /// Onda vera arrotolata intorno al cerchio.
  void _wave(Canvas canvas, Offset c, double r, List<int> voices, double alpha, Color color) {
    final path = Path();
    for (var i = 0; i <= 360; i++) {
      final p = i / 360;
      var v = 0.0;
      for (final n in voices) {
        v += hit(p * n % 1, 200, 1, 1);
      }
      final at = onCircle(c, r * (1 + 0.38 * v / sqrt(voices.length)), stepAngle(p, 1));
      i == 0 ? path.moveTo(at.dx, at.dy) : path.lineTo(at.dx, at.dy);
    }
    Paint line(double w, double a) => Paint()..style = PaintingStyle.stroke..strokeWidth = w..strokeJoin = StrokeJoin.round..color = color.withValues(alpha: a * alpha);
    canvas
      ..drawPath(path, line(8, 0.18))
      ..drawPath(path, line(2.5, 1));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, c = Offset(w / 2, (h - _ruler) / 2), radius = min(w, h - _ruler) * 0.34, markers = <(double, Color)>[];
    final hidden = e.hidden, on = heard != null;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = boardColor)
      ..drawCircle(c, radius, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = const Color(0x4094A3B8));
    var glow = 0.0;
    if (e.sub == PulseSub.song) {
      glow = _song(canvas, c, radius, markers);
    } else {
      final r = e.ratios, fast = blend(low), phase = heard?.phase ?? 0;
      if (!hidden && fast < 1) {
        for (final (k, sides) in r.indexed) {
          final color = voiceColors[k].withValues(alpha: 1 - fast);
          if (sides > 1) {
            canvas.drawPath(Path()..addPolygon([for (var i = 0; i < sides; i++) onCircle(c, radius, stepAngle(i, sides))], true), Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = color);
          }
          final age = phase * sides % 1 / (low * sides / r[0]), last = (phase * sides).floor();
          for (var i = 0; i < sides; i++) {
            final g = on && i == last ? max(0.0, 1 - age / 0.2) : 0.0;
            canvas.drawCircle(onCircle(c, radius, stepAngle(i, sides)), 5.5 + g * 6, Paint()..color = g > 0.5 ? Colors.white.withValues(alpha: 1 - fast) : color);
          }
        }
        if (on) canvas.drawLine(c, onCircle(c, radius, stepAngle(phase, 1)), Paint()..strokeWidth = 2..color = const Color(0xFFF8FAFC).withValues(alpha: max(0, 1 - fast * 1.6)));
      }
      if (!hidden && fast > 0) _wave(canvas, c, radius, r.length == 1 ? const [4] : r, fast, r.length == 1 ? voiceColors[0] : const Color(0xFFF8FAFC));
      for (final (k, x) in r.indexed) {
        final hz = low * x / r[0];
        if (on) glow = [glow, (1 - blend(hz)) * exp(-(phase * x % 1) / hz * 9), blend(hz) * 0.55].reduce(max);
        if (!hidden) markers.add((hz, voiceColors[k]));
      }
      if (hidden) drawLabel(canvas, '?', c - Offset(0, radius * 0.55), size: 54, weight: FontWeight.w800, color: const Color(0x80FBBF24));
    }
    // La «cassa» al centro pulsa a ogni colpo
    final rad = (11 + glow * 15) * 2;
    canvas.drawCircle(
        c,
        rad,
        Paint()
          ..shader = RadialGradient(colors: [const Color(0xFFFFEDB4).withValues(alpha: 0.55 + glow * 0.45), const Color(0xFFF59E0B).withValues(alpha: 0.45 + glow * 0.4), const Color(0x00F59E0B)], stops: const [0, 0.45, 1])
              .createShader(Rect.fromCircle(center: c, radius: rad)));
    _drawRuler(canvas, w, h, markers);
  }

  double _song(Canvas canvas, Offset c, double radius, List<(double, Color)> markers) {
    final s = heard?.song ?? 0, on = heard != null, voices = songVoices(s, e.songDiv, e.layers, synth.a4);
    for (final (layer, r, color) in [('bass', radius * 0.45, voiceColors[0]), ('chords', radius * 0.8, voiceColors[2]), ('melody', radius * 1.15, voiceColors[1])]) {
      final vs = [for (final v in voices) if (v.layer == layer) v];
      if (vs.isEmpty) continue;
      final base = vs.first.hz, pulse = on ? vs.map((v) => exp(-(v.t * v.hz % 1) / v.hz * 9)).reduce(max) * (1 - blend(base)) : 0.0;
      _wave(canvas, c, r * (1 + pulse * 0.08), [for (final v in vs) max(1, (6 * v.hz / base).round())], 0.35 + 0.65 * min(1, on ? vs.first.gain * 5 + pulse : 0.4), color);
      if (on) markers.addAll([for (final v in vs) if (v.hz >= 1) (v.hz, color)]);
    }
    if (on) markers.add((2, const Color(0xFFF8FAFC)));
    return on && e.layers[0] ? exp(-(s % 0.5) * 9) : 0;
  }

  /// Righello da 1 a 1000 colpi al secondo: a sinistra ritmo, a destra altezza.
  void _drawRuler(Canvas canvas, double w, double h, List<(double, Color)> markers) {
    double x(double hz) => 18 + log(hz) / log(1000) * (w - 36);
    final y = h - _ruler + 14, x20 = x(20), x0 = x(1), x1 = x(1000);
    Paint fill(Color c) => Paint()..color = c;
    canvas
      ..drawRect(Rect.fromLTRB(x0, y, x20, y + 16), fill(const Color(0x29FBBF24)))
      ..drawRect(Rect.fromLTRB(x20, y, x1, y + 16), fill(const Color(0x2938BDF8)));
    drawLabel(canvas, tr('RITMO'), Offset((x0 + x20) / 2, y + 8), size: 10, color: voiceColors[0]);
    drawLabel(canvas, tr('ALTEZZA'), Offset((x20 + x1) / 2, y + 8), size: 10, color: voiceColors[1]);
    for (var m = 21; m <= 83; m++) {
      final a = x(synth.freq(m - 0.5)), b = x(synth.freq(m + 0.5));
      canvas.drawRect(Rect.fromLTWH(a, y + 17, max(1, b - a - 0.5), 8), fill(isBlack(m) ? const Color(0xFF1E293B) : const Color(0xFFCBD5E1)));
    }
    for (final v in const [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000]) {
      final s = !e.bpm ? '$v' : v < 20 ? '${v * 60}' : '${PulseExercise.fmt(v * 0.06)}k';
      drawLabel(canvas, s, Offset(x(v.toDouble()), y + 34), size: 10, weight: FontWeight.w500, color: const Color(0xD994A3B8));
    }
    for (final (hz, color) in markers) {
      final at = x(hz.clamp(1, 1000));
      canvas
        ..drawPath(Path()..addPolygon([Offset(at, y + 2), Offset(at - 6, y - 8), Offset(at + 6, y - 8)], true), fill(color))
        ..drawRect(Rect.fromLTWH(at - 1, y, 2, 25), fill(color));
    }
  }

  @override
  bool shouldRepaint(_PulsePainter old) => true;
}
