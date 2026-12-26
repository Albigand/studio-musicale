import 'dart:math';

import 'package:flutter/material.dart';

import '../audio/synth.dart';
import '../core/i18n.dart';
import '../features/exercise.dart' show Tone;
import '../features/metro.dart';
import 'exercise_view.dart' show Feedback2;
import 'rhythm_view.dart';
import 'shell.dart' show sectionOf;
import '../theme/theme.dart';
import 'widgets.dart';

class MetroPage extends StatelessWidget {
  const MetroPage({super.key});
  @override
  Widget build(BuildContext context) => PopScope(
      onPopInvokedWithResult: (didPop, _) => didPop ? metro.stop() : null,
      child: Scaffold(
          appBar: AppBar(title: const T('Metronomo')),
          body: SafeArea(
              top: false,
              child: ListenableBuilder(
                  listenable: metro,
                  builder: (context, _) => Center(
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 720),
                          child: Column(children: [
                            Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(Gap.m, Gap.xs, Gap.m, Gap.m), children: _body(context))),
                            // avvio e tocco restano sempre sotto il pollice
                            Padding(
                                padding: const EdgeInsets.fromLTRB(Gap.m, Gap.s, Gap.m, Gap.m),
                                child: Row(children: [
                                  Expanded(child: TapPad(label: 'TAP TAP', height: 64, onTap: metro.tap)),
                                  const SizedBox(width: Gap.s),
                                  Expanded(child: PrimaryButton(metro.playing ? 'Ferma' : 'Inizia', icon: metro.playing ? Icons.stop : Icons.play_arrow, busy: metro.playing ? true : null, onTap: metro.toggle)),
                                ])),
                          ])))))));

  List<Widget> _body(BuildContext context) {
    final m = metro, size = min(MediaQuery.sizeOf(context).width - 24, max(220.0, MediaQuery.sizeOf(context).height * 0.32));
    Widget nudge(int d) => Tap(
        label: d > 0 ? '+$d BPM' : '−${-d} BPM', padding: const EdgeInsets.symmetric(horizontal: Gap.s), onTap: () => m.setBpm(m.bpm + d), child: Text(d > 0 ? '+$d' : '−${-d}', style: TextStyle(fontWeight: Weight.heavy, color: context.c.primary)));
    return [
      if (m.notice.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: Gap.s), child: Feedback2(Tone.error, m.notice)),
      Pills<MetroMode>(color: indigo, label: 'Tipo di metronomo', items: const {MetroMode.simple: 'Semplice', MetroMode.poly: 'Poliritmia', MetroMode.custom: 'Il mio ritmo'}, value: m.mode, onPick: (v) => m.change(() => m.mode = v)),
      const SizedBox(height: Gap.s),
      Center(
          child: Semantics(
              image: true,
              label: tr('Cerchio del metronomo'),
              child: ClipRRect(borderRadius: Radii.card, child: Frames(on: m.playing, builder: (_) => CustomPaint(size: Size.square(size), painter: _MetroPainter(m)))))),
      const SizedBox(height: Gap.s),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        nudge(-5),
        const SizedBox(width: Gap.s),
        nudge(-1),
        Expanded(
            child: Semantics(
                button: true,
                label: '${m.bpm} BPM, ${tr('Battiti al minuto')}',
                excludeSemantics: true,
                onTap: () => _type(context),
                child: InkWell(
                    onTap: () => _type(context),
                    child: Column(children: [FittedBox(child: Text('${m.bpm}', style: TextStyle(fontSize: Txt.huge, height: 1.1, fontWeight: Weight.heavy, color: context.c.accent))), Text('BPM · ${m.tempoName}', style: TextStyle(fontSize: Txt.caption, color: context.c.secondary))])))),
        nudge(1),
        const SizedBox(width: Gap.s),
        nudge(5),
      ]),
      Named('Velocità del metronomo', child: Slider(value: m.bpm.toDouble(), min: 20, max: 300, onChanged: m.setBpm, semanticFormatterCallback: (v) => '${v.round()} BPM')),
      T(m.tapInfo, size: Txt.caption, color: context.c.muted, align: TextAlign.center),
      const SizedBox(height: Gap.m),
      ...switch (m.mode) {
        MetroMode.simple => [
            T('Tocca i numeri dei battiti per scegliere quali accentare o silenziare.', size: Txt.small, color: context.c.secondary, align: TextAlign.center),
            const SizedBox(height: Gap.s),
            Wrap(alignment: WrapAlignment.center, spacing: Gap.s, runSpacing: Gap.s, children: [
              for (final (i, a) in m.accents.indexed)
                Tap(
                    label: 'Battito ${i + 1}: ${const ['muto', 'normale', 'accentato'][a]}',
                    padding: EdgeInsets.zero,
                    color: a == 2 ? amber : a == 1 ? amberTint : context.c.well,
                    border: a > 0 ? amber : null,
                    onTap: () => m.change(() => m.accents = [...m.accents]..[i] = (a + 2) % 3),
                    child: Text('${i + 1}', style: TextStyle(fontWeight: Weight.heavy, color: a == 2 ? ink : a == 1 ? context.c.primary : context.c.muted, decoration: a == 0 ? TextDecoration.lineThrough : null))),
            ]),
            const SizedBox(height: Gap.m),
            Row(children: [
              Expanded(child: Select<int>('Battiti per misura', raw: true, items: {for (var i = 1; i <= 16; i++) i: '$i'}, value: m.beats, onPick: m.setBeats)),
              const SizedBox(width: Gap.s),
              Expanded(child: Select<String>('Suono', items: const {'legno': 'Legno', 'bip': 'Bip', 'batteria': 'Batteria'}, value: m.kit, onPick: (v) => m.change(() => m.kit = v))),
            ]),
            LabeledRow('Suddivisione', child: Pills<int>(align: WrapAlignment.start, items: const {1: 'Battito', 2: 'Ottavi', 3: 'Terzine', 4: 'Sedicesimi'}, value: m.sub, onPick: (v) => m.change(() => m.sub = v))),
          ],
        MetroMode.poly => [
            Rich('<strong>${m.poly.where((n) => n > 0).join(' contro ')}</strong>: voci regolari che ripartono insieme. I BPM contano i colpi della prima.', align: TextAlign.center, style: TextStyle(fontSize: Txt.small, color: context.c.secondary)),
            for (var k = 0; k < 3; k++)
              Padding(
                  padding: const EdgeInsets.only(top: Gap.s),
                  child: Row(children: [
                    Container(width: 12, height: 12, decoration: BoxDecoration(color: Stage.voices[k], shape: BoxShape.circle)),
                    const SizedBox(width: Gap.s),
                    Expanded(child: T('Voce ${k + 1}', size: Txt.body, weight: Weight.strong)),
                    Stepper2(value: m.poly[k] > 0 ? '${m.poly[k]}' : '—', less: 'Voce ${k + 1}: un colpo in meno', more: 'Voce ${k + 1}: un colpo in più', onLess: m.poly[k] > (k == 2 ? 0 : 1) ? () => m.stepPoly(k, -1) : null, onMore: m.poly[k] < 16 ? () => m.stepPoly(k, 1) : null),
                  ])),
            const SizedBox(height: Gap.m),
            Pills<String>(raw: true, items: {for (final p in const ['3:2', '4:3', '5:4', '5:3', '7:4', '4:3:2', '5:4:3']) p: p}, value: m.poly.where((n) => n > 0).join(':'), onPick: (p) => m.setPoly([for (final x in p.split(':')) int.parse(x)])),
          ],
        MetroMode.custom => [
            Panel(
                child: Column(children: [
              T(m.custom.name, size: Txt.title, weight: Weight.heavy, align: TextAlign.center),
              const SizedBox(height: Gap.s),
              ExcludeSemantics(
                  child: Text([for (var i = 0; i < m.custom.n; i++) '${i > 0 && m.custom.pulses.contains(i) ? ' ' : ''}${m.custom.a[i] ? '●' : '·'}'].join(),
                      textAlign: TextAlign.center, style: TextStyle(fontSize: Txt.heading, letterSpacing: 2, color: context.c.accent))),
            ])),
            SwitchRow('Aggiungi il clic sulle pulsazioni', value: m.pulse, onChanged: (v) => m.change(() => m.pulse = v)),
            SecondaryButton('Disegna un altro ritmo nel cerchio', icon: Icons.edit_outlined, onTap: () {
              m.stop();
              Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => sectionOf('rhythm').build()));
            }),
            const SizedBox(height: Gap.s),
            T('In «Ritmi → Esplora» costruisci il ritmo e premi «Usalo come metronomo».', size: Txt.caption, color: context.c.muted),
          ],
      },
      Fold('Mettiti alla prova', icon: Icons.fitness_center, children: [
        const SizedBox(height: Gap.s),
        Select<String>('Il metronomo ogni tanto tace',
            items: const {'off': 'Mai', '3+1': '3 battute suona, 1 tace', '2+2': '2 suona, 2 tace', '4+4': '4 suona, 4 tace', 'random': 'A sorpresa'}, value: m.gap, onPick: m.setGap),
        SwitchRow('Cambia velocità da solo', value: m.ramp, onChanged: (v) => m.tweak(() => m.ramp = v)),
        if (m.ramp) ...[
          Row(children: [
            Expanded(child: Select<int>('Di quanto', raw: true, items: const {1: '1 BPM', 2: '2 BPM', 5: '5 BPM', 10: '10 BPM'}, value: m.rampStep, onPick: (v) => m.tweak(() => m.rampStep = v))),
            const SizedBox(width: Gap.s),
            Expanded(child: Select<int>('Ogni', items: const {1: '1 batt.', 2: '2 batt.', 4: '4 batt.', 8: '8 batt.', 16: '16 batt.'}, value: m.rampEvery, onPick: (v) => m.tweak(() => m.rampEvery = v))),
          ]),
          LabeledSlider(name: 'Fino a', label: '${tr('Fino a')} ${m.rampTo} BPM', value: m.rampTo.toDouble(), min: 20, max: 300, onChanged: (v) => m.tweak(() => m.rampTo = v.round())),
        ],
        if (m.trainStatus.isNotEmpty) Padding(padding: const EdgeInsets.only(top: Gap.s), child: Text(m.trainStatus, style: TextStyle(fontSize: Txt.small, fontWeight: Weight.strong, color: context.c.good))),
      ]),
      const SizedBox(height: Gap.s),
      T('Il metronomo continua anche a schermo spento: per fermarlo c\'è il pulsante nella notifica.', size: Txt.caption, color: context.c.muted, align: TextAlign.center),
    ];
  }

  Future<void> _type(BuildContext context) async {
    final field = TextEditingController(text: '${metro.bpm}');
    final v = await showDialog<int>(
        context: context,
        builder: (context) => AlertDialog(
              backgroundColor: context.c.card,
              title: const T('Battiti al minuto', size: Txt.title, weight: Weight.heavy),
              content: TextField(controller: field, autofocus: true, keyboardType: TextInputType.number, decoration: fieldStyle(context, 'BPM'), onSubmitted: (s) => Navigator.pop(context, int.tryParse(s))),
              actions: [TextButton(onPressed: () => Navigator.pop(context), child: const T('Annulla')), TextButton(onPressed: () => Navigator.pop(context, int.tryParse(field.text)), child: const T('Salva'))],
            ));
    if (v != null) metro.setBpm(v);
  }
}

class _MetroPainter extends CustomPainter {
  _MetroPainter(this.m);
  final Metro m;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), radius = size.width * 0.39, dur = m.cycleDur, silent = m.silent;
    // quando tace sparisce anche la lancetta
    final pos = m.playing && !silent ? (synth.heard - m.cycle) / dur % 1 : -1.0;
    Offset xy(double p, double r) => onCircle(c, r, stepAngle(p, 1));
    Paint line(Color col, double w) => Paint()..style = PaintingStyle.stroke..color = col..strokeWidth = w..strokeJoin = StrokeJoin.round;
    canvas.drawRect(Offset.zero & size, Paint()..color = Stage.page);
    List<(double, int)> on(List<bool> bits) => [for (var i = 0; i < bits.length; i++) if (bits[i]) (i / bits.length, 1)];
    final rings = switch (m.mode) {
      MetroMode.simple => [(radius, Stage.voices[0], [for (final (i, a) in m.accents.indexed) (i / m.beats, a)], m.beats * m.sub)],
      MetroMode.poly => [for (final (k, n) in m.poly.indexed) if (n > 0) (radius * (1 - k * 0.23), Stage.voices[k], [for (var i = 0; i < n; i++) (i / n, 1)], 0)],
      MetroMode.custom => [(radius, Stage.voices[0], on(m.custom.a), m.custom.n), if (m.custom.b.contains(true)) (radius * 0.62, Stage.voices[1], on(m.custom.b), 0)],
    };
    for (final (r, color, pts, small) in rings) {
      canvas.drawCircle(c, r, line(color.withValues(alpha: 0.33), 1.5));
      if (pts.length > 1) {
        final path = Path()..addPolygon([for (final (p, _) in pts) xy(p, r)], true);
        canvas
          ..drawPath(path, Paint()..color = color.withValues(alpha: 0.11))
          ..drawPath(path, line(color, 2.5));
      }
      for (var i = 0; i < small; i++) {
        canvas.drawCircle(xy(i / small, r), 3, Paint()..color = Stage.dim);
      }
      for (final (p, a) in pts) {
        final g = pos < 0 ? 0.0 : max(0.0, 1 - (pos - p) % 1 * dur / 0.2), size = (a == 2 ? 11 : 7.5) + g * 5;
        canvas.drawCircle(xy(p, r), size, Paint()..color = a == 0 ? Stage.page : g > 0.45 ? paper : color);
        canvas.drawCircle(xy(p, r), size, line(color, 1.5));
      }
    }
    if (pos >= 0) canvas.drawLine(c, xy(pos, radius), line(Stage.text.withValues(alpha: 0.8), 2));
    canvas.drawCircle(c, 34, Paint()..color = Stage.page);
    canvas.drawCircle(c, 34, line(Stage.grey.withValues(alpha: 0.35), 1.5));
    final now = m.mode == MetroMode.custom ? m.custom.pulses.where((i) => i / m.custom.n <= pos + 1e-6).length : (pos * (m.mode == MetroMode.simple ? m.beats : m.poly[0]) + 1e-6).floor() + 1;
    drawLabel(canvas, silent ? '…' : pos < 0 ? '♩' : '$now', c, size: Txt.page, weight: Weight.heavy);
    if (silent) drawLabel(canvas, tr('CONTINUA TU'), c + const Offset(0, 56), size: Txt.title, weight: Weight.heavy, color: Stage.good);
  }

  @override
  bool shouldRepaint(_MetroPainter old) => true;
}
