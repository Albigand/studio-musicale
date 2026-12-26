import 'dart:math';

import 'package:flutter/material.dart';

import '../audio/mic.dart';
import '../core/i18n.dart';
import '../core/music.dart';
import '../features/exercise.dart';
import '../features/voice.dart';
import 'exercise_view.dart';
import 'mic_widgets.dart';
import 'rhythm_view.dart' show boardColor, drawLabel;
import 'theme.dart';
import 'widgets.dart';

class VoiceView extends StatelessWidget {
  const VoiceView(this.e, {super.key, required this.header});
  final VoiceExercise e;
  final Widget header;

  @override
  Widget build(BuildContext context) {
    final free = e.level == null, phrase = e.sub == VoiceSub.phrase, scale = e.sub == VoiceSub.scale;
    return TopBottom(top: [
      header,
      const SizedBox(height: 10),
      if (free) ...[
        Pills<VoiceSub>(
            color: indigo,
            label: 'Esercizi per la voce',
            items: const {VoiceSub.single: 'Nota Singola', VoiceSub.interval: 'Intervalli', VoiceSub.scale: 'Scale e Modi', VoiceSub.phrase: 'Melodia'},
            value: e.sub,
            onPick: e.setSub),
        const SizedBox(height: 10),
      ],
      Center(child: MicButton(e.mic, onTap: e.toggleMic)),
      const SizedBox(height: 10),
      if (e.micFailure case final err?) ...[
        Feedback2(Tone.error, micError(err)),
        if (err is MicDenied) const Padding(padding: EdgeInsets.only(top: 8), child: Center(child: PermissionButton())),
      ] else
        Feedback2(e.tone, e.message),
      const SizedBox(height: 10),
      if (phrase) _phrase(context),
      if (scale) _chips(context),
      ValueListenableBuilder(valueListenable: e.live, builder: (context, _, _) => _live(context)),
      const SizedBox(height: 10),
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        PrimaryButton(e.playLabel, onTap: e.play, busy: e.busy),
        SecondaryButton('Riferimento (${midiName(e.root)})', icon: Icons.play_circle_outline, onTap: e.reference),
        SecondaryButton(e.nextLabel, icon: Icons.chevron_right, highlight: e.done, onTap: () => e.next(byButton: true)),
        if (e.sub == VoiceSub.interval || phrase) SecondaryButton('Fammi sentire la nota da cantare', icon: Icons.lightbulb_outline, onTap: e.hint),
        if (scale) ...[
          SecondaryButton('Suona la nota', icon: Icons.volume_up, onTap: e.playNote),
          SecondaryButton('Salta', icon: Icons.skip_next, onTap: e.skipNote),
          SecondaryButton('Da capo', icon: Icons.restart_alt, onTap: e.restart),
        ],
      ]),
    ], bottom: [
      if (scale) ..._scaleOptions(context),
      if (!scale && !phrase || free) const SizedBox(height: 8),
      SwitchRow('Vale in qualsiasi ottava', value: e.anyOctave, onChanged: e.setAnyOctave),
      if (e.sub == VoiceSub.interval || scale) SwitchRow('Bordone continuo (usa le cuffie)', value: e.droneOn, onChanged: e.setDrone),
      if (e.sub == VoiceSub.interval && free) SwitchRow('Anche discendenti', value: e.descending, onChanged: e.setDescending),
      if (scale) ...[
        SwitchRow('Suona ogni nota prima di me', value: e.playEach, onChanged: (v) {
          e.playEach = v;
          e.refresh();
        }),
        SwitchRow('Percorso: passa da sola alla scala dopo', value: e.guided, onChanged: (v) {
          e.guided = v;
          e.refresh();
        }),
      ],
    ]);
  }

  Widget _live(BuildContext context) {
    final c = context.c;
    Widget box(String label, Widget big, Widget small) => Expanded(
        child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(color: c.control, borderRadius: BorderRadius.circular(14)),
            child: Column(children: [T(label, size: 11, color: c.muted, align: TextAlign.center), FittedBox(child: big), small])));
    TextStyle big(Color color) => TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: color);
    return Column(children: [
      IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        box('Da Cantare', Text(e.targetTitle, style: big(c.accent)), T(e.targetInfo, size: 11, color: c.secondary, align: TextAlign.center)),
        box('Nota Cantata Ora', Text(e.detected, style: big(e.centered ? c.good : c.accent)),
            // due righe sempre riservate: il grafico non salta a ogni nota
            ConstrainedBox(constraints: BoxConstraints(minHeight: MediaQuery.textScalerOf(context).scale(11) * 3), child: T(e.detail, size: 11, color: c.secondary, align: TextAlign.center))),
      ])),
      const SizedBox(height: 8),
      Semantics(
          label: tr('Stabilità Intonazione'),
          value: '${min(100, (e.hold / e.holdNeeded * 100).round())}%',
          child: ClipRRect(borderRadius: BorderRadius.circular(8), child: LinearProgressIndicator(minHeight: 10, value: min(1, e.hold / e.holdNeeded), color: const Color(0xFF10B981), backgroundColor: c.well))),
      Padding(padding: const EdgeInsets.only(top: 4, bottom: 8), child: T('Tieni la nota per ${decimal('${e.holdNeeded}'.replaceFirst('.0', ''))} s', size: 11, color: c.muted)),
      Semantics(
          image: true,
          label: tr('Grafico dell\'intonazione nel tempo'),
          child: ClipRRect(borderRadius: BorderRadius.circular(18), child: CustomPaint(size: Size(double.infinity, max(220, MediaQuery.sizeOf(context).height * 0.3)), painter: _VoicePainter(e)))),
    ]);
  }

  Widget _slot(BuildContext context, String text, {required bool past, required bool now, String? above}) => Container(
      constraints: const BoxConstraints(minWidth: 40),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
          color: now ? amber.withValues(alpha: 0.25) : past ? const Color(0xFF10B981).withValues(alpha: 0.18) : context.c.well,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: now ? amber : past ? const Color(0xFF10B981) : context.c.border)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (above != null) Text(above, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: context.c.muted)),
        Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: context.c.primary)),
      ]));

  Widget _phrase(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(alignment: WrapAlignment.center, spacing: 5, runSpacing: 5, children: [
        for (final (i, n) in e.seq.indexed)
          _slot(context, e.done || i < e.idx || i == 0 || e.difficulty == 'easy' || (i == e.idx && e.hinted) ? e.name(e.root + n.semis) : '?', past: e.done || i < e.idx, now: !e.done && i == e.idx),
      ]));

  Widget _chips(BuildContext context) {
    final from = max(0, min(e.idx - 2, e.seq.length - 10));
    return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(children: [
          SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final (k, n) in e.seq.skip(from).take(10).indexed)
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: _slot(context, e.name(e.root + n.semis), above: '${n.degree}', past: from + k < e.idx, now: from + k == e.idx)),
              ])),
          const SizedBox(height: 4),
          T('Nota ${e.idx + 1} di ${e.seq.length}', size: 12, color: context.c.muted),
        ]));
  }

  List<Widget> _scaleOptions(BuildContext context) => [
        Select<String>('Scala', items: {for (final s in scales) s.id: s.name}, value: e.scale.id, onPick: (id) => e.setScale(scale: scales.firstWhere((s) => s.id == id))),
        const SizedBox(height: 10),
        Select<String>('Schema', items: {for (final p in VoiceExercise.patterns) p.id: p.name}, value: e.pattern, onPick: (id) => e.setScale(pattern: id)),
        const SizedBox(height: 4),
        T(VoiceExercise.patterns.firstWhere((p) => p.id == e.pattern).hint, size: 12, color: context.c.muted),
        if (e.pattern != 'modes') Padding(padding: const EdgeInsets.only(top: 8), child: Pills<int>(align: WrapAlignment.start, items: const {1: '1 ottava', 2: '2 ottave'}, value: e.octaves, onPick: (v) => e.setScale(octaves: v))),
        const SizedBox(height: 8),
        LabeledSlider(name: 'Velocità dell\'ascolto', label: '${e.speed} BPM', value: e.speed.toDouble(), min: 30, max: 200, onChanged: (v) => e.setSpeed(v.round())),
      ];
}

/// Note ferme al loro posto, come una tastiera girata di lato: quando cambia la richiesta si sposta la fascia, non il disegno.
class _VoicePainter extends CustomPainter {
  _VoicePainter(this.e);
  final VoiceExercise e;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, phrase = e.sub == VoiceSub.phrase, seqMode = phrase || e.sub == VoiceSub.scale;
    final all = [for (final n in e.seq) e.root + n.semis], notes = e.setup.notes;
    final (lo0, hi0) = switch (e.sub) {
      VoiceSub.single => (notes.first, notes.last),
      VoiceSub.interval => (e.root - (e.descending ? 12 : 1), e.root + 12),
      VoiceSub.phrase => (e.root, e.root + 12),
      VoiceSub.scale => (all.reduce(min), all.reduce(max)),
    };
    final lo = lo0 - 2, hi = hi0 + 2, px = h / (hi - lo + 1);
    double y(num m) => h - (m - lo + 0.5) * px;
    const gutter = 46.0;
    final nowX = seqMode ? gutter + (w - gutter) * 0.52 : w - 70;
    final inScale = {...phrase ? scaleNotes(e.root, e.phraseScale) : seqMode ? all : [for (final m in notes) if (majorOffsets.contains((m - e.setup.rootPc) % 12)) m]};
    Paint fill(Color c) => Paint()..color = c;
    Paint line(Color c, double s) => Paint()..color = c..strokeWidth = s..strokeCap = StrokeCap.round;

    canvas.clipRect(Offset.zero & size);
    for (var m = lo; m <= hi; m++) {
      canvas.drawRect(Rect.fromLTWH(gutter, y(m) - px / 2, w, px - 0.5), fill(isBlack(m) ? boardColor : const Color(0xFF151B27)));
    }
    if (e.sub != VoiceSub.single) {
      for (var m = e.root; m <= hi; m += 12) {
        for (var x = gutter; x < w; x += 11) {
          canvas.drawLine(Offset(x, y(m)), Offset(x + 6, y(m)), Paint()..color = const Color(0x8CFBBF24)..strokeWidth = 1.5);
        }
      }
    }
    final band = max(6.0, e.tolerance * 2 * px), l = e.history, stepX = (nowX - gutter) / VoiceExercise.historyLength, x0 = nowX - l.length * stepX;
    void block(double x1, double x2, int m, Color c) => canvas.drawRect(Rect.fromLTRB(max(gutter, x1), y(m) - band / 2, x2, y(m) + band / 2), fill(c));
    // Note richieste nei secondi scorsi: restano dov'erano, così si vede il salto da una all'altra
    for (var i = 0, j = 0; i < l.length; i = j) {
      for (j = i + 1; j < l.length && l[j].target == l[i].target; j++) {}
      if (l[i].target case final t?) block(x0 + i * stepX, x0 + j * stepX, t, const Color(0x4010B981));
    }
    if (seqMode) {
      final bw = max(26.0, (w - nowX) / 7), bh = (px * 0.9).clamp(12.0, 18.0);
      for (final (i, n) in e.seq.indexed) {
        final x = nowX + (i - e.idx) * bw, now = i == e.idx, past = i < e.idx;
        if (x > w || x < gutter || (past && l.isNotEmpty)) continue;
        if (phrase && !past && i > 0 && !e.targetVisible) continue; // ancora da indovinare
        canvas.drawRect(Rect.fromLTWH(x + 1, y(all[i]) - bh / 2, bw - 2, bh), fill(now ? const Color(0xBF10B981) : past ? const Color(0x3894A3B8) : const Color(0x73818CF8)));
        drawLabel(canvas, '${n.degree}', Offset(x + bw / 2, y(all[i])), size: 10);
      }
    } else if (e.targetVisible) {
      final from = l.isEmpty ? gutter : nowX;
      block(from, w, e.target, const Color(0x6610B981));
      canvas.drawLine(Offset(from, y(e.target)), Offset(w, y(e.target)), line(const Color(0xFF34D399), 2));
    }
    canvas.drawLine(Offset(nowX, 0), Offset(nowX, h), line(const Color(0x4DF8FAFC), 1));

    double cy(double m) => max(7, min(h - 7, y(m)));
    for (var i = 1; i < l.length; i++) {
      final a = l[i - 1].midi, b = l[i].midi;
      if (a == null || b == null || (a - b).abs() > 5) continue;
      canvas.drawLine(Offset(x0 + (i - 1) * stepX, cy(a)), Offset(x0 + i * stepX, cy(b)), line(l[i].ok ? const Color(0xFF34D399) : const Color(0xFFF59E0B), 3.5));
    }
    if (l.isNotEmpty && l.last.midi != null) {
      final m = l.last.midi!, color = l.last.ok ? const Color(0xFF10B981) : const Color(0xFFFBBF24);
      canvas.drawCircle(Offset(nowX, cy(m)), 6, fill(color));
      if (m > hi + 0.5 || m < lo - 0.5) {
        drawLabel(canvas, '${m > hi ? '↑' : '↓'} ${e.name(m.round())}', Offset(nowX - 12, cy(m) + (m > hi ? 6 : -6)), weight: FontWeight.w800, color: color, anchor: Alignment.centerRight);
      }
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, gutter, h), fill(boardColor));
    for (var m = lo; m <= hi; m++) {
      final wanted = m == e.target && e.targetVisible, tonic = e.sub != VoiceSub.single && m >= e.root && (m - e.root) % 12 == 0;
      if (!wanted && !tonic && !inScale.contains(m) && (px < 10 || (isBlack(m) && px < 15))) continue;
      drawLabel(canvas, e.name(m), Offset(gutter - 6, y(m)),
          size: px < 11 ? 9 : 11, weight: wanted || tonic ? FontWeight.w800 : FontWeight.w500, color: wanted ? const Color(0xFF34D399) : tonic ? const Color(0xFFFBBF24) : const Color(0xCC94A3B8), anchor: Alignment.centerRight);
    }
  }

  @override
  bool shouldRepaint(_VoicePainter old) => true;
}
