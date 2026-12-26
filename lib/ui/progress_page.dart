import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/music.dart';
import '../core/progress.dart';
import '../core/settings.dart';
import '../core/util.dart';
import '../features/daily.dart';
import 'exercise_view.dart';
import 'theme.dart';
import 'today_tab.dart';
import 'widgets.dart';

String areaName(String a) => data['areas'][a] as String;

class ProgressPage extends StatelessWidget {
  const ProgressPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const T('Progressi')),
      body: ListenableBuilder(
          listenable: progress,
          builder: (context, _) {
            final all = progress.topics(), weak = progress.weak().take(6).toList(), review = DailyPlan.review();
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              const Panel(child: StatsLine()),
              const SectionTitle('Risposte negli ultimi 14 giorni'),
              const _Chart(),
              const SectionTitle('Da ripassare'),
              if (weak.isEmpty)
                T(all.isEmpty ? 'Fai qualche esercizio e qui troverai i punti su cui insistere.' : 'Niente di critico: nelle ultime risposte sei sopra il 70% ovunque. Prova un livello più alto.', size: 13, color: context.c.secondary)
              else ...[
                for (final t in weak) _TopicRow(t, withArea: true),
                if (review.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: PrimaryButton('Allenati su questi', icon: Icons.play_arrow, onTap: () => startDaily(context, review, review: true))),
              ],
              const SectionTitle('Tutti gli argomenti'),
              T(all.isEmpty ? 'Ancora nessuna risposta registrata.' : 'La percentuale guarda le ultime 12 risposte di ogni argomento, contando solo il primo tentativo.', size: 13, color: context.c.secondary),
              for (final a in (data['areas'] as Map).keys.cast<String>())
                if (progress.area(a) case final s when s.tot > 0)
                  Fold('${tr(areaName(a))}: ${jsRound(100 * s.now)}% · ${tr('${s.tot} ${s.tot == 1 ? 'risposta' : 'risposte'}')}', raw: true, icon: Icons.insights, children: [
                    for (final t in stableSorted(progress.topics(a), (x, y) => x.now != y.now ? x.now.compareTo(y.now) : y.tot - x.tot)) _TopicRow(t),
                  ]),
              const SavePanel(),
            ]);
          }));
}

class _TopicRow extends StatelessWidget {
  const _TopicRow(this.t, {this.withArea = false});
  final TopicStat t;
  final bool withArea;
  @override
  Widget build(BuildContext context) {
    final pct = jsRound(100 * t.now), color = levelColor(context, t);
    return MergeSemantics(
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (withArea) T(areaName(t.area), size: 11, weight: FontWeight.w700, color: context.c.muted),
              Row(children: [
                Expanded(child: Text(topicName(t), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.c.primary))),
                if (pct < 70 && t.last.length >= 3) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(Icons.priority_high, size: 16, color: color)),
                Text('$pct% · ${tr('${t.tot} ${t.tot == 1 ? 'volta' : 'volte'}')}', style: TextStyle(fontSize: 12, color: context.c.secondary)),
              ]),
              const SizedBox(height: 5),
              ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(minHeight: 7, value: t.now, color: color, backgroundColor: context.c.well)),
            ])));
  }
}

/// Le note si leggono con la notazione scelta adesso, non con quella di quando si è risposto.
String topicName(TopicStat t) {
  final p = int.tryParse(t.id);
  return p != null && p >= 0 && p < 12 && (t.area == 'notes' || t.area == 'sing') ? pcName(p) : tr(t.name);
}

class _Chart extends StatefulWidget {
  const _Chart();
  @override
  State<_Chart> createState() => _ChartState();
}

class _ChartState extends State<_Chart> {
  int? _picked;
  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 13; i >= 0; i--) addDays(dayKey(), -i)];
    List<int> of(String d) => progress.days[d] ?? const [0, 0];
    final top = max(1, days.map((d) => of(d)[1]).reduce(max));
    String tell(String d) {
      final [ok, tot] = of(d);
      final [_, m, g] = [for (final x in d.split('-')) int.parse(x)];
      return tot == 0 ? '$g/$m: nessuna risposta' : '$g/$m: $tot ${tot == 1 ? 'risposta' : 'risposte'}, $ok ${ok == 1 ? 'giusta' : 'giuste'} (${jsRound(100 * ok / tot)}%)';
    }

    final [ok, tot] = of(dayKey());
    final idle = tot == 0 ? 'Oggi non hai ancora risposto a nessuna domanda.' : 'Oggi: $tot ${tot == 1 ? 'risposta' : 'risposte'}, $ok ${ok == 1 ? 'giusta' : 'giuste'}. Tocca una barra per gli altri giorni.';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
          height: 130,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, d) in days.indexed)
              Expanded(
                  child: Semantics(
                      button: true,
                      label: tr(tell(d)),
                      excludeSemantics: true,
                      onTap: () => setState(() => _picked = i),
                      child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _picked = i),
                          child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: Column(children: [
                                Expanded(
                                    child: Container(
                                        alignment: Alignment.bottomCenter,
                                        decoration: BoxDecoration(color: context.c.well, borderRadius: BorderRadius.circular(6), border: _picked == i ? Border.all(color: context.c.accent) : null),
                                        child: FractionallySizedBox(
                                            heightFactor: of(d)[1] == 0 ? 0 : max(0.05, of(d)[1] / top),
                                            widthFactor: 1,
                                            child: DecoratedBox(decoration: BoxDecoration(color: i == 13 ? amber : indigo, borderRadius: BorderRadius.circular(6)))))),
                                SizedBox(
                                    height: 20,
                                    child: OverflowBox(
                                        maxWidth: 60,
                                        child: Text(i == 13 ? tr('oggi') : i.isOdd && i < 12 ? [for (final x in d.split('-').skip(1).toList().reversed) int.parse(x)].join('/') : '',
                                            textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 10, color: context.c.muted)))),
                              ]))))),
          ])),
      const SizedBox(height: 6),
      Semantics(liveRegion: true, child: T(_picked == null ? idle : tell(days[_picked!]), size: 13, color: context.c.secondary)),
    ]);
  }
}

/// Salvataggio da copiare: serve per cambiare telefono, e funziona anche con quello del sito.
class SavePanel extends StatefulWidget {
  const SavePanel({super.key});
  @override
  State<SavePanel> createState() => _SavePanelState();
}

class _SavePanelState extends State<SavePanel> {
  final _text = TextEditingController();
  String _status = '';
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    await Clipboard.setData(ClipboardData(text: exportCode(progress, stats)));
    if (mounted) setState(() => _status = 'Salvataggio copiato: incollalo in una nota o mandatelo per messaggio.');
  }

  void _import() {
    final ok = importCode(_text.text, progress, stats);
    if (ok) _text.clear();
    setState(() => _status = ok ? 'Salvataggio ripristinato ✓' : 'Questo testo non è un salvataggio valido: incollalo per intero.');
  }

  @override
  Widget build(BuildContext context) => Fold('Salva o sposta i tuoi dati', icon: Icons.save_outlined, children: [
        T('I progressi restano solo su questo telefono. Per non perderli, o per portarli su un altro dispositivo, copia il salvataggio e incollalo di là: vale anche per il sito.', size: 13, color: context.c.secondary),
        const SizedBox(height: 10),
        SecondaryButton('Copia il salvataggio', icon: Icons.copy, onTap: _export),
        const SizedBox(height: 14),
        TextField(controller: _text, minLines: 2, maxLines: 4, decoration: fieldStyle(context, 'Incolla qui un salvataggio')),
        const SizedBox(height: 8),
        ConfirmButton('Ripristina', confirm: 'I dati di questo telefono verranno sostituiti. Sicuro?', onConfirm: _import),
        if (_status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Semantics(liveRegion: true, child: T(_status, size: 13, color: context.c.accent))),
      ]);
}
