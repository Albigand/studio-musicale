import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/clock.dart';
import '../audio/synth.dart';
import '../core/i18n.dart';
import '../core/rhythm.dart';
import '../features/metro.dart';
import '../features/rhythm.dart';
import 'exercise_view.dart';
import 'instrument.dart' show markNames;
import 'metro_page.dart';
import 'shell.dart';
import '../theme/theme.dart';
import 'widgets.dart';


class RhythmView extends StatelessWidget {
  const RhythmView(this.e, {super.key, required this.header});
  final RhythmExercise e;
  final Widget header;

  @override
  Widget build(BuildContext context) {
    final free = e.level == null;
    return TopBottom(top: [
      header,
      const SizedBox(height: Gap.s),
      if (free) ...[
        Pills<RhythmSub>(
            color: indigo,
            label: 'Attività sui ritmi',
            items: const {RhythmSub.explore: 'Esplora', RhythmSub.quiz: 'Riconosci', RhythmSub.dictation: 'Ricostruisci', RhythmSub.tap: 'Suona a Tempo'},
            value: e.sub,
            onPick: e.setSub),
        const SizedBox(height: Gap.s),
      ],
      Feedback2(e.tone, e.message),
      const SizedBox(height: Gap.s),
      Wrap(alignment: WrapAlignment.center, spacing: Gap.s, runSpacing: Gap.s, children: [
        PrimaryButton(e.playLabel, icon: e.playing ? Icons.stop : Icons.play_arrow, onTap: e.play, busy: e.busy),
        SecondaryButton(e.nextLabel, icon: Icons.chevron_right, highlight: e.answered || e.tapDone, onTap: () => e.next(byButton: true)),
      ]),
      const SizedBox(height: Gap.m),
      _Board(e),
      const SizedBox(height: Gap.s),
      Row(children: [
        Expanded(
            child: LabeledSlider(
                name: 'Velocità', label: '${e.meter.unit} = ${e.bpm} BPM', value: e.bpm.toDouble(), min: 40, max: 180, onChanged: e.sub == RhythmSub.tap && e.playing ? null : (v) => e.setBpm(v.round()))),
        if (e.sub != RhythmSub.tap)
          Pill('Metronomo', on: e.click, icon: const Icon(Icons.timer_outlined), onTap: () {
            e.click = !e.click;
            e.refresh();
          }),
      ]),
      if (e.sub == RhythmSub.explore) ..._explore(context),
    ], bottom: [
      if (e.sub == RhythmSub.quiz) ChoiceGrid(minWidth: 140, children: [for (final r in e.options) ChoiceCard(title: r.name, mark: e.choices[r.id], onTap: () => e.guess(r))]),
      if (e.sub == RhythmSub.dictation) ...[
        _Strip(e),
        const SizedBox(height: Gap.s),
        Wrap(alignment: WrapAlignment.center, spacing: Gap.s, runSpacing: Gap.s, children: [
          SecondaryButton('Verifica', icon: Icons.check, highlight: !e.answered, onTap: e.answered ? null : e.verify),
          SecondaryButton(e.playMine ? 'Torna all\'originale' : 'Ascolta il mio', icon: e.playMine ? Icons.hearing : Icons.play_arrow, onTap: e.toggleMine),
        ]),
        const SizedBox(height: Gap.s),
        T('La lancetta salta da una casella all\'altra insieme al suono: quando senti un colpo, accendi la casella su cui si trova. Il suono più acuto del metronomo è sempre l\'1.', size: Txt.caption, color: context.c.muted),
      ],
      if (e.sub == RhythmSub.tap) ..._tap(context, free),
      if (free && (e.sub == RhythmSub.quiz || e.sub == RhythmSub.dictation)) Padding(padding: const EdgeInsets.only(top: Gap.m), child: _MeterPicker(e)),
      if (free && e.sub != RhythmSub.explore) CalibrationPanel(e.calibration),
    ]);
  }

  List<Widget> _tap(BuildContext context, bool free) => [
        Semantics(liveRegion: true, child: Text(tr(e.tapResult), textAlign: TextAlign.center, style: TextStyle(fontSize: Txt.title, fontWeight: Weight.heavy, color: context.c.accent))),
        const SizedBox(height: Gap.s),
        TapPad(label: 'BATTI QUI', onTap: e.tap),
        const SizedBox(height: Gap.s),
        T('I pallini interni mostrano dove hai battuto: verdi a tempo, rossi fuori.', size: Txt.caption, color: context.c.muted, align: TextAlign.center),
        if (free) ...[
          const SizedBox(height: Gap.m),
          Select<String>('Ritmo da suonare',
              items: {
                for (final (i, r) in e.tapList.indexed) r.id: '${e.passed.contains(r.id) ? '✓ ' : ''}${i + 1}. ${tr(r.name)}${e.pick == 'mix' ? ' · ${r.meter}' : ''}',
              },
              raw: true,
              value: e.tapRhythm!.id,
              onPick: (id) => e.pickTap(e.tapList.firstWhere((r) => r.id == id))),
          const SizedBox(height: Gap.s),
          T('Superati: ${e.tapList.where((r) => e.passed.contains(r.id)).length} di ${e.tapList.length}', size: Txt.caption, color: context.c.secondary),
          LabeledRow('Ascolta prima', child: Pills<int>(align: WrapAlignment.start, items: const {1: '1 giro', 2: '2 giri', 4: '4 giri'}, value: e.listenCycles, onPick: e.setListen)),
          _MeterPicker(e),
        ],
      ];

  List<Widget> _explore(BuildContext context) {
    final n = RhythmExercise.hits(e.a), g = gaps(e.a);
    Widget fact(String label, String value) => Expanded(child: MergeSemantics(child: Column(children: [T(label, size: Txt.micro, color: context.c.muted), T(value, align: TextAlign.center, size: Txt.body, weight: Weight.heavy)])));
    return [
      _Strip(e),
      const SizedBox(height: Gap.s),
      Wrap(alignment: WrapAlignment.center, spacing: Gap.s, runSpacing: Gap.s, children: [
        Pill('Ruota', icon: const Icon(Icons.rotate_left), label: 'Ruota indietro di un passo', onTap: () => e.rotate(-1)),
        Pill('Ruota', icon: const Icon(Icons.rotate_right), label: 'Ruota avanti di un passo', onTap: () => e.rotate(1)),
        if (e.steps.isEven) Pill('Inverti metà', icon: const Icon(Icons.swap_horiz), onTap: () => e.rotate(e.steps ~/ 2)),
        Pill('Svuota', icon: const Icon(Icons.clear), onTap: e.clear),
        Pill('Usalo come metronomo', icon: const Icon(Icons.timer_outlined), onTap: () {
          e.stop();
          metro.useRhythm(e);
          openPage(context, const MetroPage());
        }),
      ]),
      const SizedBox(height: Gap.m),
      Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        T(e.title, size: Txt.title, weight: Weight.heavy),
        const SizedBox(height: Gap.xs),
        Rich(e.original ? e.rhythm.info : 'Hai creato una tua variazione. Ascolta come cambia il carattere quando sposti anche un solo punto.', style: TextStyle(fontSize: Txt.small, height: 1.45, color: context.c.secondary)),
        const SizedBox(height: Gap.m),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          fact('Colpi', '$n su ${e.steps}'),
          fact('Distanze', n > 0 ? g.join(' – ') : '—'),
          fact('Forma', n > 1 ? (isSymmetric(e.a) ? 'Simmetrica' : 'Asimmetrica') : '—'),
        ]),
      ])),
      const SizedBox(height: Gap.m),
      _MeterPicker(e),
      _Library(e),
      _Share(e),
      CalibrationPanel(e.calibration),
    ];
  }
}

/// Il cerchio: si tocca per accendere i colpi o, nella prova, per battere il tempo.
class _Board extends StatelessWidget {
  const _Board(this.e);
  final RhythmExercise e;
  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context), size = min(screen.width - 24, max(260.0, screen.height * 0.42)).clamp(200.0, 420.0);
    return Semantics(
        image: true,
        label: tr('Cerchio del ritmo: ogni punto è un passo della battuta'),
        child: Listener(
            onPointerDown: (p) => e.sub == RhythmSub.tap ? e.tap(touchAge(p)) : null,
            child: GestureDetector(
                onTapUp: e.sub == RhythmSub.tap ? null : (d) => _touch(d.localPosition, size),
                child: ClipRRect(
                    borderRadius: Radii.card,
                    child: Frames(on: e.playing, builder: (_) => CustomPaint(size: Size.square(size), painter: _BoardPainter(e, e.playing ? e.clock.heardStep : -1)))))));
  }

  void _touch(Offset p, double size) {
    final d = p - Offset(size / 2, size / 2), dist = d.distance, ra = size * 0.385, rb = size * 0.235;
    final main = (dist - ra).abs() < 30;
    if (!main && !(e.sub == RhythmSub.explore && (dist - rb).abs() < 24)) return;
    e.toggleStep(main, ((atan2(d.dy, d.dx) + pi / 2) / (2 * pi) * e.steps).round() % e.steps);
  }
}

double stepAngle(num i, int n) => i / n * 2 * pi - pi / 2;
Offset onCircle(Offset center, double r, double angle) => center + Offset(cos(angle), sin(angle)) * r;

void drawLabel(Canvas canvas, String text, Offset at, {double size = 12, FontWeight weight = Weight.strong, Color color = paper, Alignment anchor = Alignment.center}) {
  final p = TextPainter(text: TextSpan(text: text, style: TextStyle(fontFamily: 'Inter', fontSize: size, fontWeight: weight, color: color)), textDirection: TextDirection.ltr)..layout();
  p.paint(canvas, at - Offset(p.width * (anchor.x + 1) / 2, p.height * (anchor.y + 1) / 2));
  p.dispose();
}

/// Poligono dei colpi, con l'alone del sito.
void drawPolygon(Canvas canvas, Offset center, List<bool> bits, double r, Color color) {
  final pts = [for (var i = 0; i < bits.length; i++) if (bits[i]) onCircle(center, r, stepAngle(i, bits.length))];
  if (pts.length < 2) return;
  final path = Path()..addPolygon(pts, true);
  canvas
    ..drawPath(path, Paint()..color = color.withValues(alpha: 0.13))
    ..drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 7..strokeJoin = StrokeJoin.round..color = color.withValues(alpha: 0.22))
    ..drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..color = color);
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.e, this.k);
  final RhythmExercise e;

  /// Passo che si sta sentendo; negativo = fermo.
  final double k;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), ra = size.width * 0.385, rb = size.width * 0.235, n = e.steps;
    canvas.drawRect(Offset.zero & size, Paint()..color = Stage.page);
    final pos = k < 0 ? -1.0 : k % n / n;
    // In «Ricostruisci» la lancetta scatta e resta ferma sulla casella che suona:
    // se scorresse, nel tempo di riconoscere il colpo sarebbe già vicina alla casella dopo
    final hand = k < 0 ? -1.0 : e.sub == RhythmSub.dictation ? (k % n).floor() / n : pos;
    double glowAt(int i) => pos < 0 ? 0 : max(0, 1 - (pos * n - i) % n * e.clock.stepDur() / 0.22);
    Paint line(Color color, double w) => Paint()..style = PaintingStyle.stroke..color = color..strokeWidth = w;

    for (var i = 0; i < n; i++) {
      if (e.isPulse(i)) canvas.drawLine(c, onCircle(c, ra, stepAngle(i, n)), line(Stage.grey.withValues(alpha: e.isStrong(i) && e.meter.strong.length > 1 ? 0.38 : 0.13), 1));
    }
    final rings = [(e.a, ra, Stage.voices[0], true), if (e.sub == RhythmSub.explore) (e.b, rb, Stage.voices[1], false)];
    for (final (bits, r, color, _) in rings) {
      canvas.drawCircle(c, r, line(color.withValues(alpha: 0.4), 1.5));
      if (e.revealed) drawPolygon(canvas, c, bits, r, color);
    }
    for (final (bits, r, color, main) in rings) {
      for (var i = 0; i < n; i++) {
        final at = onCircle(c, r, stepAngle(i, n)), on = e.revealed && bits[i], mark = main ? e.marks?.elementAt(i) : null, glow = on ? glowAt(i) : 0.0;
        final col = switch (mark) { Mark.correct => Stage.good, Mark.wrong => Stage.bad, Mark.hint => Stage.hint, _ => color };
        if (glow > 0) canvas.drawCircle(at, 8 + glow * 13, Paint()..color = paper.withValues(alpha: 0.35 * glow));
        final radius = on || mark != null ? 7 + glow * 3 : main ? 4.5 : 3.5;
        canvas.drawCircle(at, radius, Paint()..color = on ? (glow > 0.5 ? paper : col) : Stage.page);
        canvas.drawCircle(at, radius, line(col, mark == Mark.hint ? 3 : 1.5));
        // con tanti passi si numerano solo i battiti
        if (main && (n <= 20 || i % e.meter.div == 0)) {
          drawLabel(canvas, '${i + 1}', onCircle(c, r + min(22, r * 0.14), stepAngle(i, n)), weight: e.isPulse(i) ? Weight.heavy : Weight.medium, color: on ? Stage.text : Stage.grey.withValues(alpha: 0.75));
        }
      }
    }
    for (final m in e.taps) {
      canvas.drawCircle(onCircle(c, ra * 0.84, stepAngle(m.pos, 1)), 4, Paint()..color = m.ok ? Stage.good.withValues(alpha: 0.85) : Stage.bad.withValues(alpha: 0.85));
    }
    if (hand >= 0) {
      final tip = onCircle(c, ra, stepAngle(hand, 1));
      if (e.sub == RhythmSub.dictation) canvas.drawCircle(tip, 14, line(Stage.text, 2.5));
      canvas.drawLine(c, tip, line(Stage.text.withValues(alpha: 0.75), 2));
      canvas.drawCircle(c, 4, Paint()..color = Stage.text);
    }
    drawLabel(canvas, e.meter.sig, const Offset(14, 24), size: Txt.page, weight: Weight.heavy, color: Stage.text, anchor: Alignment.centerLeft);
    if (hasGroupings(e.meter.num, e.meter.den) && !e.neutral) {
      drawLabel(canvas, e.meter.groups.join(e.meter.groups.length > 5 ? '' : '+'), const Offset(14, 46), color: Stage.grey.withValues(alpha: 0.95), anchor: Alignment.centerLeft);
    }
    if (!e.revealed) drawLabel(canvas, '?', c - Offset(0, ra * 0.4), size: Txt.huge, weight: Weight.heavy, color: Stage.voices[0].withValues(alpha: 0.5));
    if (e.sub == RhythmSub.tap && e.playing) {
      final beats = k / e.meter.beat, per = n / e.meter.beat, cycle = (beats / per).floor(), listen = e.roundListen, left = (listen * per - beats).ceil();
      const total = RhythmExercise.playCycles;
      drawLabel(canvas, tr(cycle >= listen ? 'SUONA ${min(cycle - listen + 1, total)}/$total' : left <= 3 ? 'TOCCA A TE FRA $left' : 'ASCOLTA'), c + Offset(0, ra * 0.4),
          size: Txt.title, weight: Weight.heavy, color: cycle < listen ? Stage.voices[1] : Stage.good);
    }
  }

  @override
  bool shouldRepaint(_BoardPainter old) => true;
}

/// Griglia lineare: lo stesso ritmo "srotolato", con caselle grandi da toccare.
class _Strip extends StatelessWidget {
  const _Strip(this.e);
  final RhythmExercise e;
  @override
  Widget build(BuildContext context) {
    final n = e.steps, cols = n <= 8 ? n : n.isEven && n <= 16 ? n ~/ 2 : n % 3 == 0 && n <= 24 ? n ~/ (n / 8).ceil() : 8;
    int step() => e.playing && e.clock.heardStep >= 0 ? e.clock.heardStep.floor() % n : -1;
    return Frames(
        on: e.playing,
        watch: step,
        builder: (context) {
          final now = step();
          Widget cell(bool main, int i) {
            final on = (main ? e.a : e.b)[i], mark = main ? e.marks?.elementAt(i) : null, color = main ? Stage.voices[0] : Stage.voices[1];
            final fill = switch (mark) { Mark.correct => Stage.good, Mark.wrong => Stage.bad, Mark.hint => Stage.hint, _ => on ? color : context.c.well };
            return Expanded(
                child: Semantics(
                    button: true,
                    toggled: on,
                    value: mark == null ? null : tr(markNames[mark]!),
                    label: tr('${main ? 'Voce principale' : 'Seconda voce'}, passo ${i + 1}'),
                    onTap: () => e.toggleStep(main, i),
                    excludeSemantics: true,
                    child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => e.toggleStep(main, i),
                        child: Padding(
                            padding: EdgeInsets.fromLTRB(e.isStrong(i) && i % cols != 0 ? Gap.xs : 1.5, 2, 1.5, 2),
                            child: Container(
                                height: 44,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: fill, borderRadius: Radii.small, border: Border.all(width: i == now ? 3 : 1, color: i == now ? context.c.primary : e.isPulse(i) ? context.c.muted : context.c.border)),
                                child: main
                                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                                        Text('${i + 1}', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: Txt.caption, fontWeight: e.isPulse(i) ? Weight.heavy : Weight.medium, color: on || mark != null ? ink : context.c.secondary)),
                                        // l'esito non può stare solo nel colore
                                        if (mark != null) Icon(switch (mark) { Mark.wrong => Icons.close, Mark.hint => Icons.priority_high, _ => Icons.check }, size: IconSize.small, color: ink),
                                      ])
                                    : null)))));
          }

          return Column(children: [
            for (var r = 0; r < n; r += cols)
              for (final main in [true, if (e.sub == RhythmSub.explore) false])
                Padding(
                    padding: EdgeInsets.only(bottom: main && e.sub == RhythmSub.explore ? 0 : Gap.xs),
                    child: Row(children: [for (var i = r; i < r + cols; i++) i < n ? cell(main, i) : const Expanded(child: SizedBox())])),
          ]);
        });
  }
}

/// Pulsante grande per battere il tempo: reagisce quando il dito scende, non quando si alza.
class TapPad extends StatefulWidget {
  const TapPad({super.key, required this.label, required this.onTap, this.height = 92});
  final String label;
  final double height;
  final void Function(double age) onTap;
  @override
  State<TapPad> createState() => _TapPadState();
}

class _TapPadState extends State<TapPad> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      label: tr(widget.label),
      onTap: () => widget.onTap(0),
      excludeSemantics: true,
      child: Listener(
          onPointerDown: (e) {
            widget.onTap(touchAge(e));
            setState(() => _down = true);
          },
          onPointerUp: (_) => setState(() => _down = false),
          onPointerCancel: (_) => setState(() => _down = false),
          child: GestureDetector(
              // evita che lo scorrimento della pagina rubi il tocco
              onVerticalDragStart: (_) {},
              child: AnimatedContainer(
                  duration: Motion.press,
                  constraints: BoxConstraints(minHeight: widget.height),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(Gap.m),
                  decoration: BoxDecoration(color: _down ? amber : context.c.control, borderRadius: Radii.card, border: Border.all(width: 2, color: amber)),
                  child: Text(tr(widget.label), textAlign: TextAlign.center, style: TextStyle(fontSize: Txt.heading, fontWeight: Weight.heavy, color: _down ? ink : context.c.primary))))));
}

class _MeterPicker extends StatelessWidget {
  const _MeterPicker(this.e);
  final RhythmExercise e;
  @override
  Widget build(BuildContext context) {
    final custom = e.pick != 'mix' && (e.customMeter || !meters.contains(e.pick)), explore = e.sub == RhythmSub.explore;
    final (num, den) = custom ? parseSig(e.pick) : (15, 8);
    return Column(children: [
      Select<String>('Tempo della battuta', items: {'mix': 'Tutti i tempi', for (final m in meters) m: m, 'custom': 'Altro…'}, value: custom ? 'custom' : e.pick, onPick: (v) => v == 'custom' ? e.selectMeter('15/8', custom: true) : e.selectMeter(v)),
      if (custom) ...[
        const SizedBox(height: Gap.s),
        Row(children: [
          Expanded(child: Select<int>('Quanti battiti, da 2 a 16', raw: true, items: {for (var i = 2; i <= 16; i++) i: '$i'}, value: num, onPick: (v) => e.selectMeter('$v/$den', custom: true))),
          const SizedBox(width: Gap.s),
          Expanded(child: Select<int>('Figura che vale un battito', raw: true, items: const {4: '4', 8: '8', 16: '16'}, value: den, onPick: (v) => e.selectMeter('$num/$v', custom: true))),
        ]),
      ],
      if (explore) ...[
        const SizedBox(height: Gap.s),
        Select<int>('Divisioni del cerchio', items: {for (final d in {...e.divisions, e.meter.div}) d: e.divisionName(d)}, value: e.meter.div, onPick: e.setDiv),
        if (hasGroupings(e.meter.num, e.meter.den)) ...[
          const SizedBox(height: Gap.s),
          Select<String>('Accenti', raw: true, items: {for (final g in {e.meter.groups.join('+'), for (final g in groupings(e.meter.num)) g.join('+')}) g: g}, value: e.meter.groups.join('+'), onPick: (v) => e.setGroups([for (final x in v.split('+')) int.parse(x)])),
        ],
      ],
    ]);
  }
}

class _Library extends StatelessWidget {
  const _Library(this.e);
  final RhythmExercise e;
  static const _groups = {'mine': 'I tuoi ritmi', 'base': 'Fondamentali', 'latin': 'Latini', 'africa': 'Africani e Flamenco', 'meters': 'Altri tempi', 'gen': 'Raggruppamenti'};
  @override
  Widget build(BuildContext context) {
    final all = e.library;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final g in _groups.entries)
        if (all.any((r) => r.group == g.key)) ...[
          SectionTitle(g.value),
          Wrap(spacing: Gap.s, runSpacing: Gap.s, children: [
            for (final r in all)
              if (r.group == g.key) ...[
                Pill(e.pick == 'mix' && g.key == 'meters' ? '${tr(r.name)}  ${r.meter}' : tr(r.name), raw: true, on: r.id == e.rhythm.id, onTap: () => e.choose(r)),
                if (g.key == 'mine')
                  ConfirmButton('Elimina ${r.name}', key: ValueKey(r.id), confirm: 'Elimino?', compact: true, onConfirm: () {
                    RhythmStore.remove(r);
                    e.refresh();
                  }),
              ],
          ]),
        ],
    ]);
  }
}

class _Share extends StatefulWidget {
  const _Share(this.e);
  final RhythmExercise e;
  @override
  State<_Share> createState() => _ShareState();
}

class _ShareState extends State<_Share> {
  final _name = TextEditingController(), _code = TextEditingController();
  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    final e = widget.e, name = cleanRhythmName(_name.text.trim().isEmpty ? tr(e.title) : _name.text);
    await Clipboard.setData(ClipboardData(text: '${tr('Ascolta il mio ritmo «$name» (${e.meter.sig}): apri Ritmi, poi «Salva e condividi», e incolla questo codice:')}\n${e.codeOf(name)}'));
    e.shareStatus = 'Messaggio copiato: incollalo in una chat. Chi lo riceve lo incolla qui sotto.';
    e.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    return Fold('Salva e condividi', icon: Icons.save_outlined, children: [
      const SizedBox(height: Gap.s),
      TextField(controller: _name, maxLength: 40, decoration: fieldStyle(context, 'Nome del ritmo').copyWith(counterText: '')),
      const SizedBox(height: Gap.s),
      Wrap(spacing: Gap.s, runSpacing: Gap.s, children: [
        SecondaryButton('Salva', icon: Icons.save_outlined, onTap: () => e.saveCurrent(_name.text) ? _name.clear() : null),
        SecondaryButton('Copia per un amico', icon: Icons.ios_share, onTap: _copy),
      ]),
      const SizedBox(height: Gap.m),
      TextField(controller: _code, minLines: 1, maxLines: 4, decoration: fieldStyle(context, 'Incolla qui un ritmo ricevuto')),
      const SizedBox(height: Gap.s),
      SecondaryButton('Apri', icon: Icons.download, onTap: () => e.openCode(_code.text) ? _code.clear() : null),
      if (e.shareStatus.isNotEmpty) Padding(padding: const EdgeInsets.only(top: Gap.s), child: Semantics(liveRegion: true, child: T(e.shareStatus, size: Txt.small, color: context.c.accent))),
    ]);
  }
}

/// Taratura del ritardo fra suono e schermo: nei Ritmi e nelle Impostazioni.
class CalibrationPanel extends StatefulWidget {
  const CalibrationPanel(this.shared, {super.key});
  final Calibration? shared; // null = pannello a sé, nelle Impostazioni
  @override
  State<CalibrationPanel> createState() => _CalibrationPanelState();
}

class _CalibrationPanelState extends State<CalibrationPanel> {
  late final _c = widget.shared ?? Calibration();
  late final _life = AppLifecycleListener(onPause: _c.cancel);
  @override
  void initState() {
    super.initState();
    _life;
  }

  @override
  void dispose() {
    _life.dispose();
    if (widget.shared == null) _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: _c,
      builder: (context, _) => Fold('Suono e lancetta non vanno insieme?', icon: Icons.speed, children: [
            T('Cuffie Bluetooth e casse senza fili aggiungono un ritardo che l\'app non conosce. Batti insieme a otto suoni e lo misuro io, oppure regolalo a mano.', size: Txt.small, color: context.c.secondary),
            const SizedBox(height: Gap.s),
            SecondaryButton(_c.running ? 'Annulla' : 'Tara battendo a tempo', icon: _c.running ? Icons.close : Icons.touch_app_outlined, onTap: _c.running ? _c.cancel : _c.start),
            if (_c.running) Padding(padding: const EdgeInsets.only(top: Gap.s), child: TapPad(label: 'Batti qui', height: 72, onTap: _c.tap)),
            if (_c.status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: Gap.s), child: Semantics(liveRegion: true, child: T(_c.status, size: Txt.small, color: context.c.accent))),
            const SizedBox(height: Gap.s),
            LabeledSlider(name: 'Ritardo del suono in millisecondi', label: '${(synth.extraDelay * 1000).round()} ms', value: synth.extraDelay * 1000, min: 0, max: 500, divisions: 100, onChanged: (v) => _c.setDelay(v / 1000)),
          ]));
}
