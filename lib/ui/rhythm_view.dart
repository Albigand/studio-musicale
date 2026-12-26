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
import 'metro_page.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

const colorA = Color(0xFFFBBF24), colorB = Color(0xFF38BDF8), boardColor = Color(0xFF0B0E14);

class RhythmView extends StatelessWidget {
  const RhythmView(this.e, {super.key, required this.header});
  final RhythmExercise e;
  final Widget header;

  @override
  Widget build(BuildContext context) {
    final free = e.level == null;
    return TopBottom(top: [
      header,
      const SizedBox(height: 10),
      if (free) ...[
        Pills<RhythmSub>(
            color: indigo,
            label: 'Attività sui ritmi',
            items: const {RhythmSub.explore: 'Esplora', RhythmSub.quiz: 'Riconosci', RhythmSub.dictation: 'Ricostruisci', RhythmSub.tap: 'Suona a Tempo'},
            value: e.sub,
            onPick: e.setSub),
        const SizedBox(height: 10),
      ],
      Feedback2(e.tone, e.message),
      const SizedBox(height: 10),
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        PrimaryButton(e.playLabel, icon: e.playing ? Icons.stop : Icons.play_arrow, onTap: e.play, busy: e.busy),
        SecondaryButton(e.nextLabel, icon: Icons.chevron_right, highlight: e.answered || e.tapDone, onTap: () => e.next(byButton: true)),
      ]),
      const SizedBox(height: 12),
      _Board(e),
      const SizedBox(height: 8),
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
        const SizedBox(height: 10),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          SecondaryButton('Verifica', icon: Icons.check, highlight: !e.answered, onTap: e.answered ? null : e.verify),
          SecondaryButton(e.playMine ? 'Torna all\'originale' : 'Ascolta il mio', icon: e.playMine ? Icons.hearing : Icons.play_arrow, onTap: e.toggleMine),
        ]),
        const SizedBox(height: 8),
        T('La lancetta salta da una casella all\'altra insieme al suono: quando senti un colpo, accendi la casella su cui si trova. Il suono più acuto del metronomo è sempre l\'1.', size: 12, color: context.c.muted),
      ],
      if (e.sub == RhythmSub.tap) ..._tap(context, free),
      if (free && (e.sub == RhythmSub.quiz || e.sub == RhythmSub.dictation)) Padding(padding: const EdgeInsets.only(top: 12), child: _MeterPicker(e)),
      if (free && e.sub != RhythmSub.explore) CalibrationPanel(e.calibration),
    ]);
  }

  List<Widget> _tap(BuildContext context, bool free) => [
        Semantics(liveRegion: true, child: Text(tr(e.tapResult), textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.c.accent))),
        const SizedBox(height: 8),
        TapPad(label: 'BATTI QUI', onTap: e.tap),
        const SizedBox(height: 8),
        T('I pallini interni mostrano dove hai battuto: verdi a tempo, rossi fuori.', size: 12, color: context.c.muted, align: TextAlign.center),
        if (free) ...[
          const SizedBox(height: 12),
          Select<String>('Ritmo da suonare',
              items: {
                for (final (i, r) in e.tapList.indexed) r.id: '${e.passed.contains(r.id) ? '✓ ' : ''}${i + 1}. ${tr(r.name)}${e.pick == 'mix' ? ' · ${r.meter}' : ''}',
              },
              raw: true,
              value: e.tapRhythm!.id,
              onPick: (id) => e.pickTap(e.tapList.firstWhere((r) => r.id == id))),
          const SizedBox(height: 6),
          T('Superati: ${e.tapList.where((r) => e.passed.contains(r.id)).length} di ${e.tapList.length}', size: 12, color: context.c.secondary),
          LabeledRow('Ascolta prima', child: Pills<int>(align: WrapAlignment.start, items: const {1: '1 giro', 2: '2 giri', 4: '4 giri'}, value: e.listenCycles, onPick: e.setListen)),
          _MeterPicker(e),
        ],
      ];

  List<Widget> _explore(BuildContext context) {
    final n = RhythmExercise.hits(e.a), g = gaps(e.a);
    Widget fact(String label, String value) => Expanded(child: MergeSemantics(child: Column(children: [T(label, size: 11, color: context.c.muted), Text(tr(value), textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: context.c.primary))])));
    return [
      _Strip(e),
      const SizedBox(height: 10),
      Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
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
      const SizedBox(height: 12),
      Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        T(e.title, size: 16, weight: FontWeight.w800),
        const SizedBox(height: 4),
        Rich(e.original ? e.rhythm.info : 'Hai creato una tua variazione. Ascolta come cambia il carattere quando sposti anche un solo punto.', style: TextStyle(fontSize: 13, height: 1.45, color: context.c.secondary)),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          fact('Colpi', '$n su ${e.steps}'),
          fact('Distanze', n > 0 ? g.join(' – ') : '—'),
          fact('Forma', n > 1 ? (isSymmetric(e.a) ? 'Simmetrica' : 'Asimmetrica') : '—'),
        ]),
      ])),
      const SizedBox(height: 12),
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
                    borderRadius: BorderRadius.circular(20),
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

void drawLabel(Canvas canvas, String text, Offset at, {double size = 12, FontWeight weight = FontWeight.w700, Color color = Colors.white, Alignment anchor = Alignment.center}) {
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
    canvas.drawRect(Offset.zero & size, Paint()..color = boardColor);
    final pos = k < 0 ? -1.0 : k % n / n;
    // In «Ricostruisci» la lancetta scatta e resta ferma sulla casella che suona:
    // se scorresse, nel tempo di riconoscere il colpo sarebbe già vicina alla casella dopo
    final hand = k < 0 ? -1.0 : e.sub == RhythmSub.dictation ? (k % n).floor() / n : pos;
    double glowAt(int i) => pos < 0 ? 0 : max(0, 1 - (pos * n - i) % n * e.clock.stepDur() / 0.22);
    Paint line(Color color, double w) => Paint()..style = PaintingStyle.stroke..color = color..strokeWidth = w;

    for (var i = 0; i < n; i++) {
      if (e.isPulse(i)) canvas.drawLine(c, onCircle(c, ra, stepAngle(i, n)), line(const Color(0xFF94A3B8).withValues(alpha: e.isStrong(i) && e.meter.strong.length > 1 ? 0.38 : 0.13), 1));
    }
    final rings = [(e.a, ra, colorA, true), if (e.sub == RhythmSub.explore) (e.b, rb, colorB, false)];
    for (final (bits, r, color, _) in rings) {
      canvas.drawCircle(c, r, line(color.withValues(alpha: 0.4), 1.5));
      if (e.revealed) drawPolygon(canvas, c, bits, r, color);
    }
    for (final (bits, r, color, main) in rings) {
      for (var i = 0; i < n; i++) {
        final at = onCircle(c, r, stepAngle(i, n)), on = e.revealed && bits[i], mark = main ? e.marks?.elementAt(i) : null, glow = on ? glowAt(i) : 0.0;
        final col = switch (mark) { Mark.correct => const Color(0xFF34D399), Mark.wrong => const Color(0xFFF87171), Mark.hint => const Color(0xFFFDE047), _ => color };
        if (glow > 0) canvas.drawCircle(at, 8 + glow * 13, Paint()..color = Colors.white.withValues(alpha: 0.35 * glow));
        final radius = on || mark != null ? 7 + glow * 3 : main ? 4.5 : 3.5;
        canvas.drawCircle(at, radius, Paint()..color = on ? (glow > 0.5 ? Colors.white : col) : boardColor);
        canvas.drawCircle(at, radius, line(col, mark == Mark.hint ? 3 : 1.5));
        // con tanti passi si numerano solo i battiti
        if (main && (n <= 20 || i % e.meter.div == 0)) {
          drawLabel(canvas, '${i + 1}', onCircle(c, r + min(22, r * 0.14), stepAngle(i, n)), weight: e.isPulse(i) ? FontWeight.w800 : FontWeight.w500, color: on ? const Color(0xFFF8FAFC) : const Color(0xBF94A3B8));
        }
      }
    }
    for (final m in e.taps) {
      canvas.drawCircle(onCircle(c, ra * 0.84, stepAngle(m.pos, 1)), 4, Paint()..color = m.ok ? const Color(0xD934D399) : const Color(0xD9F87171));
    }
    if (hand >= 0) {
      final tip = onCircle(c, ra, stepAngle(hand, 1));
      if (e.sub == RhythmSub.dictation) canvas.drawCircle(tip, 14, line(const Color(0xFFF8FAFC), 2.5));
      canvas.drawLine(c, tip, line(const Color(0xBFF8FAFC), 2));
      canvas.drawCircle(c, 4, Paint()..color = const Color(0xFFF8FAFC));
    }
    drawLabel(canvas, e.meter.sig, const Offset(14, 24), size: 24, weight: FontWeight.w900, color: const Color(0xFFF8FAFC), anchor: Alignment.centerLeft);
    if (hasGroupings(e.meter.num, e.meter.den) && !e.neutral) {
      drawLabel(canvas, e.meter.groups.join(e.meter.groups.length > 5 ? '' : '+'), const Offset(14, 46), color: const Color(0xF294A3B8), anchor: Alignment.centerLeft);
    }
    if (!e.revealed) drawLabel(canvas, '?', c - Offset(0, ra * 0.4), size: 54, weight: FontWeight.w800, color: colorA.withValues(alpha: 0.5));
    if (e.sub == RhythmSub.tap && e.playing) {
      final beats = k / e.meter.beat, per = n / e.meter.beat, cycle = (beats / per).floor(), listen = e.roundListen, left = (listen * per - beats).ceil();
      const total = RhythmExercise.playCycles;
      drawLabel(canvas, tr(cycle >= listen ? 'SUONA ${min(cycle - listen + 1, total)}/$total' : left <= 3 ? 'TOCCA A TE FRA $left' : 'ASCOLTA'), c + Offset(0, ra * 0.4),
          size: 16, weight: FontWeight.w800, color: cycle < listen ? colorB : const Color(0xFF34D399));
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
    return Frames(
        on: e.playing,
        builder: (context) {
          final now = e.playing && e.clock.heardStep >= 0 ? e.clock.heardStep.floor() % n : -1;
          Widget cell(bool main, int i) {
            final on = (main ? e.a : e.b)[i], mark = main ? e.marks?.elementAt(i) : null, color = main ? colorA : colorB;
            final fill = switch (mark) { Mark.correct => const Color(0xFF34D399), Mark.wrong => const Color(0xFFF87171), Mark.hint => const Color(0xFFFDE047), _ => on ? color : context.c.well };
            return Expanded(
                child: Semantics(
                    button: true,
                    toggled: on,
                    label: tr('${main ? 'Voce principale' : 'Seconda voce'}, passo ${i + 1}'),
                    onTap: () => e.toggleStep(main, i),
                    excludeSemantics: true,
                    child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => e.toggleStep(main, i),
                        child: Padding(
                            padding: EdgeInsets.fromLTRB(e.isStrong(i) && i % cols != 0 ? 5 : 1.5, 2, 1.5, 2),
                            child: Container(
                                height: 40,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(9), border: Border.all(width: i == now ? 3 : 1, color: i == now ? context.c.primary : e.isPulse(i) ? context.c.muted : context.c.border)),
                                child: main ? Text('${i + 1}', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 12, fontWeight: e.isPulse(i) ? FontWeight.w800 : FontWeight.w500, color: on || mark != null ? ink : context.c.secondary)) : null)))));
          }

          return Column(children: [
            for (var r = 0; r < n; r += cols)
              for (final main in [true, if (e.sub == RhythmSub.explore) false])
                Padding(
                    padding: EdgeInsets.only(bottom: main && e.sub == RhythmSub.explore ? 0 : 4),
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
                  duration: const Duration(milliseconds: 60),
                  constraints: BoxConstraints(minHeight: widget.height),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: _down ? amber : context.c.control, borderRadius: BorderRadius.circular(20), border: Border.all(width: 2, color: amber)),
                  child: Text(tr(widget.label), textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _down ? ink : context.c.primary))))));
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
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Select<int>('Quanti battiti, da 2 a 16', raw: true, items: {for (var i = 2; i <= 16; i++) i: '$i'}, value: num, onPick: (v) => e.selectMeter('$v/$den', custom: true))),
          const SizedBox(width: 10),
          Expanded(child: Select<int>('Figura che vale un battito', raw: true, items: const {4: '4', 8: '8', 16: '16'}, value: den, onPick: (v) => e.selectMeter('$num/$v', custom: true))),
        ]),
      ],
      if (explore) ...[
        const SizedBox(height: 10),
        Select<int>('Divisioni del cerchio', items: {for (final d in {...e.divisions, e.meter.div}) d: e.divisionName(d)}, value: e.meter.div, onPick: e.setDiv),
        if (hasGroupings(e.meter.num, e.meter.den)) ...[
          const SizedBox(height: 10),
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
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final r in all)
              if (r.group == g.key) ...[
                Pill(e.pick == 'mix' && g.key == 'meters' ? '${tr(r.name)}  ${r.meter}' : tr(r.name), raw: true, on: r.id == e.rhythm.id, onTap: () => e.choose(r)),
                if (g.key == 'mine') _Delete(r, () {
                  RhythmStore.remove(r);
                  e.refresh();
                }),
              ],
          ]),
        ],
    ]);
  }
}

class _Delete extends StatefulWidget {
  _Delete(this.r, this.onConfirm) : super(key: ValueKey(r.id));
  final RhythmDef r;
  final VoidCallback onConfirm;
  @override
  State<_Delete> createState() => _DeleteState();
}

class _DeleteState extends State<_Delete> {
  bool _ask = false;
  Timer? _calm;
  void _tap() {
    if (_ask) return widget.onConfirm();
    setState(() => _ask = true); // due tocchi, come per il Reset
    _calm = Timer(const Duration(seconds: 3), () => setState(() => _ask = false));
  }

  @override
  void dispose() {
    _calm?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Tap(
      label: _ask ? 'Elimino?' : 'Elimina ${widget.r.name}',
      onTap: _tap,
      color: _ask ? const Color(0xFFDC2626) : null,
      child: _ask ? const T('Elimino?', size: 13, weight: FontWeight.w700, color: Colors.white) : Icon(Icons.delete_outline, size: 20, color: context.c.primary));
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
      const SizedBox(height: 6),
      TextField(controller: _name, maxLength: 40, decoration: fieldStyle(context, 'Nome del ritmo').copyWith(counterText: '')),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        SecondaryButton('Salva', icon: Icons.save_outlined, onTap: () => e.saveCurrent(_name.text) ? _name.clear() : null),
        SecondaryButton('Copia per un amico', icon: Icons.ios_share, onTap: _copy),
      ]),
      const SizedBox(height: 14),
      TextField(controller: _code, minLines: 1, maxLines: 4, decoration: fieldStyle(context, 'Incolla qui un ritmo ricevuto')),
      const SizedBox(height: 8),
      SecondaryButton('Apri', icon: Icons.download, onTap: () => e.openCode(_code.text) ? _code.clear() : null),
      if (e.shareStatus.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Semantics(liveRegion: true, child: T(e.shareStatus, size: 13, color: context.c.accent))),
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
            T('Cuffie Bluetooth e casse senza fili aggiungono un ritardo che l\'app non conosce. Batti insieme a otto suoni e lo misuro io, oppure regolalo a mano.', size: 13, color: context.c.secondary),
            const SizedBox(height: 10),
            SecondaryButton(_c.running ? 'Annulla' : 'Tara battendo a tempo', icon: _c.running ? Icons.close : Icons.touch_app_outlined, onTap: _c.running ? _c.cancel : _c.start),
            if (_c.running) Padding(padding: const EdgeInsets.only(top: 10), child: TapPad(label: 'Batti qui', height: 72, onTap: _c.tap)),
            if (_c.status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Semantics(liveRegion: true, child: T(_c.status, size: 13, color: context.c.accent))),
            const SizedBox(height: 8),
            LabeledSlider(name: 'Ritardo del suono in millisecondi', label: '${(synth.extraDelay * 1000).round()} ms', value: synth.extraDelay * 1000, min: 0, max: 500, divisions: 100, onChanged: (v) => _c.setDelay(v / 1000)),
          ]));
}
