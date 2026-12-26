import 'dart:math';

import 'package:flutter/material.dart';

import '../audio/synth.dart';
import '../core/i18n.dart';
import '../core/music.dart';
import '../core/settings.dart';
import '../features/tuner.dart';
import 'mic_widgets.dart';
import 'rhythm_view.dart' show drawLabel;
import 'settings_page.dart';
import '../theme/theme.dart';
import 'widgets.dart';

class TunerPage extends StatefulWidget {
  const TunerPage({super.key});
  @override
  State<TunerPage> createState() => TunerPageState();
}

class TunerPageState extends State<TunerPage> {
  final t = Tuner();
  @override
  void initState() {
    super.initState();
    settings.addListener(t.retune);
  }

  @override
  void dispose() {
    settings.removeListener(t.retune);
    t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
      onPopInvokedWithResult: (didPop, _) => didPop ? t.silence() : null,
      child: Scaffold(
          appBar: AppBar(title: const T('Accordatore')),
          body: SafeArea(
              top: false,
              child: ListenableBuilder(
                  listenable: t,
                  builder: (context, _) => Center(
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 720), child: ListView(padding: const EdgeInsets.fromLTRB(Gap.m, Gap.xs, Gap.m, Gap.xl), children: _body(context))))))));

  List<Widget> _body(BuildContext context) {
    final on = t.cents != null && t.target != null, good = t.tuned, a4 = settings.a4;
    final tuning = t.tuning;
    return [
      Center(child: MicButton(t.mic, label: 'Accorda col Microfono', onTap: t.toggleMic)),
      const SizedBox(height: Gap.m),
      // riga di altezza fissa: la pagina non salta mentre si gira la chiavetta
      ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(child: Semantics(liveRegion: true, child: T(t.status, size: Txt.title, weight: Weight.heavy, align: TextAlign.center, color: good ? context.c.good : context.c.primary)))),
      if (t.denied) const Center(child: PermissionButton()),
      const SizedBox(height: Gap.s),
      ClipRRect(
          borderRadius: Radii.card,
          child: ColoredBox(
              color: Stage.page,
              child: Column(children: [
                const SizedBox(height: Gap.s),
                Text(on ? midiName(t.target!) : '—', style: TextStyle(fontSize: Txt.huge, height: 1.1, fontWeight: Weight.heavy, color: good ? Stage.good : amber)),
                Text(on ? t.centsText : 'A = ${decimal(a4.toStringAsFixed(a4 % 1 == 0 ? 0 : 1))} Hz', style: const TextStyle(fontSize: Txt.title, fontWeight: Weight.strong, color: paper)),
                Text(on ? tr(t.hz) : ' ', style: const TextStyle(fontSize: Txt.caption, color: Stage.grey)),
                Semantics(image: true, label: tr('Scostamento dalla nota in cent, nel tempo'), child: CustomPaint(size: Size(double.infinity, max(170, MediaQuery.sizeOf(context).height * 0.24)), painter: _TunerPainter(t))),
              ]))),
      const SizedBox(height: Gap.m),
      Select<String>('Strumento', items: {for (final i in Tuner.instruments) i.id: i.name}, value: t.inst.id, onPick: (v) => t.pick(inst: v)),
      if (tuning != null) ...[
        if (t.inst.sets.length > 1) LabeledRow('Numero di corde', child: Pills<int>(align: WrapAlignment.start, raw: true, items: {for (final n in t.inst.sets.keys) n: '$n'}, value: t.strings, onPick: (n) => t.pick(strings: n))),
        const SizedBox(height: Gap.m),
        Select<int>('Accordatura', items: {for (final (i, x) in t.inst.sets[t.strings]!.indexed) i: x.name}, value: t.preset, onPick: (v) => t.pick(strings: t.strings, preset: v)),
        const SizedBox(height: Gap.m),
        Select<int>('Corda da accordare',
            raw: true,
            items: {-1: tr('riconosci da solo'), for (final (i, m) in tuning.notes.indexed) m: '${tr(t.stringName(i))} · ${midiName(m)}'},
            value: t.locked ?? -1,
            onPick: (v) => t.lock(v < 0 ? null : v)),
      ],
      const ReferencePitch(),
      const SectionTitle('A orecchio: tocca una nota e accorda su quella'),
      Pills<bool>(align: WrapAlignment.start, items: const {true: 'Nota continua', false: 'Corda pizzicata'}, value: t.heldSound, onPick: t.setHeld),
      if (tuning == null) ...[
        const SizedBox(height: Gap.s),
        Align(alignment: Alignment.centerLeft, child: Stepper2(value: tr('Ottava ${t.octave}'), less: 'Ottava sotto', more: 'Ottava sopra', onLess: t.octave > 1 ? () => t.moveOctave(-1) : null, onMore: t.octave < 6 ? () => t.moveOctave(1) : null)),
      ],
      const SizedBox(height: Gap.s),
      ChoiceGrid(minWidth: 130, children: [
        for (final (i, m) in t.notes.indexed)
          Tap(
              selected: t.ref == m,
              color: t.ref == m ? amber : context.c.control,
              border: t.target == m && t.mic.running ? context.c.good : context.c.subtle,
              onTap: () => t.playRef(m),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(midiName(m), style: TextStyle(fontSize: Txt.heading, fontWeight: Weight.heavy, color: t.ref == m ? ink : context.c.primary)),
                Text('${tuning == null ? '' : '${tr(t.stringName(i))} · '}${synth.freq(m).toStringAsFixed(1)} Hz', textAlign: TextAlign.center, style: TextStyle(fontSize: Txt.micro, color: t.ref == m ? ink : context.c.secondary)),
              ])),
      ]),
    ];
  }
}

/// Quadrante in alto, andamento nel tempo sotto.
class _TunerPainter extends CustomPainter {
  _TunerPainter(this.t);
  final Tuner t;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    double x(double cents) => w / 2 + cents.clamp(-50, 50) / 50 * (w / 2 - 24);
    const top = 58.0, green = Stage.good, grey = Stage.grey;
    Paint line(Color c, double s) => Paint()..color = c..strokeWidth = s..strokeCap = StrokeCap.round;
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(Rect.fromLTRB(x(-5), 0, x(5), h), Paint()..color = Stage.good.withValues(alpha: 0.16));
    for (var v = -50; v <= 50; v += 5) {
      final zero = v == 0, at = x(v.toDouble());
      canvas
        ..drawLine(Offset(at, top), Offset(at, top - (v % 10 == 0 ? 14 : 8)), line(zero ? green : grey.withValues(alpha: 0.45), zero ? 2.5 : 1))
        ..drawLine(Offset(at, top + 24), Offset(at, h), line(zero ? green.withValues(alpha: 0.6) : grey.withValues(alpha: 0.07), 1));
      if (v % 20 == 0 || v.abs() == 50) drawLabel(canvas, v > 0 ? '+$v' : '$v', Offset(at, top + 12), size: Txt.micro, weight: Weight.medium, color: zero ? green : grey);
    }
    if (t.cents case final c?) {
      final at = x(c), p = Paint()..color = t.tuned ? green : Stage.voices[0];
      canvas
        ..drawPath(Path()..addPolygon([Offset(at, top - 12), Offset(at - 9, top - 34), Offset(at + 9, top - 34)], true), p)
        ..drawRect(Rect.fromLTWH(at - 1.5, top - 12, 3, 12), p);
    }
    const y0 = top + 26;
    final dy = (h - y0 - 6) / Tuner.maxPoints, l = t.history, n = l.length; // l'adesso è in alto, il passato scende
    for (var i = 1; i < n; i++) {
      final a = l[i - 1], b = l[i];
      if (a == null || b == null || (b - a).abs() > 60) continue;
      canvas.drawLine(Offset(x(a), y0 + (n - i) * dy), Offset(x(b), y0 + (n - 1 - i) * dy), line(b.abs() <= Tuner.okCents ? green : amber, 3));
    }
    drawLabel(canvas, tr('♭ bassa'), const Offset(10, 14), color: grey, anchor: Alignment.centerLeft);
    drawLabel(canvas, tr('alta ♯'), Offset(w - 10, 14), color: grey, anchor: Alignment.centerRight);
  }

  @override
  bool shouldRepaint(_TunerPainter old) => true;
}
