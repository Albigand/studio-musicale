import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/progress.dart';
import '../core/settings.dart';
import '../core/util.dart';
import '../features/daily.dart';
import 'exercise_view.dart';
import 'mine_page.dart';
import 'progress_page.dart';
import 'shell.dart';
import '../theme/theme.dart';
import 'widgets.dart';

IconData blockIcon(DailyBlock b) => b.gen != null ? genIcons[b.gen]! : sectionOf(b.mode).icon;

class TodayTab extends StatefulWidget {
  const TodayTab({super.key});
  @override
  State<TodayTab> createState() => _TodayTabState();
}

class _TodayTabState extends State<TodayTab> {
  // dopo mezzanotte, riaprendo l'app, il programma dev'essere quello nuovo
  late final _life = AppLifecycleListener(onResume: () => setState(() {}));
  @override
  void initState() {
    super.initState();
    _life;
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([settings, progress]),
      builder: (context, _) {
        final plan = DailyPlan.today(), n = dailyStreak(progress), done = progress.daily[dayKey()], player = settings.player, last = DailyPlan.last;
        return TabPage(title: 'Oggi', children: [
          Text(MaterialLocalizations.of(context).formatFullDate(DateTime.now()), style: TextStyle(fontSize: Txt.small, color: context.c.secondary)),
          const SizedBox(height: Gap.m),
          Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Ends(
              icon: Icon(Icons.local_fire_department, color: n > 0 ? context.c.accent : context.c.muted),
              T(n > 0 ? '$n ${n == 1 ? 'giorno' : 'giorni'} di fila' : 'Comincia oggi la tua serie di giorni', weight: Weight.heavy),
              T('Circa ${DailyPlan.minutes(plan)} minuti', size: Txt.caption, color: context.c.secondary),
            ),
            const SizedBox(height: Gap.m),
            const T('Dieci minuti, cinque esercizi', size: Txt.heading, weight: Weight.heavy),
            const SizedBox(height: Gap.xs),
            T('Ogni giorno un programma diverso. Quello che sbagli torna più spesso, e il livello sale da solo quando migliori.', size: Txt.small, color: context.c.secondary),
            const SizedBox(height: Gap.s),
            for (final (i, b) in plan.indexed)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: Gap.s),
                  child: Ends(
                    icon: Icon(blockIcon(b), color: context.c.accent, size: IconSize.large),
                    T('${i + 1}. ${tr(b.title)}', raw: true, size: Txt.body, weight: Weight.strong),
                    T('${b.n} domande', size: Txt.caption, color: context.c.muted),
                  )),
            const SizedBox(height: Gap.s),
            SizedBox(width: double.infinity, child: PrimaryButton(done == null ? 'Inizia' : 'Rifallo', icon: done == null ? Icons.play_arrow : Icons.replay, onTap: () => startDaily(context, DailyPlan.today()))),
            if (done != null && last == null)
              Padding(padding: const EdgeInsets.only(top: Gap.s), child: T('Oggi l\'hai già fatto: ${done[0]} su ${done[1]}. Torna domani per uno nuovo, oppure rifallo.', size: Txt.small, weight: Weight.strong, color: context.c.good)),
          ])),
          if (last != null) ...[const SizedBox(height: Gap.m), ResultPanel(last)],
          const SizedBox(height: Gap.m),
          SectionTile(
              icon: InstrumentIcon(player.id ?? 'any', size: IconSize.large),
              title: player.id == null ? 'Che strumento suoni?' : 'Programma su misura per: ${tr(player.name)}',
              info: 'Serve a scegliere gli esercizi giusti per te e il programma del giorno.',
              onTap: () => openPage(context, const MinePage())),
          SwitchRow('Includi il canto (serve il microfono)', value: settings.dailyVoice, onChanged: (v) => settings.update(() => settings.dailyVoice = v)),
          const SizedBox(height: Gap.s),
          SectionTile(icon: const Icon(Icons.bar_chart), title: 'Progressi', info: 'Risposte, argomenti da ripassare e salvataggio.', onTap: () => openPage(context, const ProgressPage())),
        ]);
      });
}

Future<void> startDaily(BuildContext context, List<DailyBlock> blocks, {bool review = false}) => openPage(context, DailyPage(DailySession(blocks, review: review)));

class ResultPanel extends StatelessWidget {
  const ResultPanel(this.r, {super.key});
  final DailyResult r;
  @override
  Widget build(BuildContext context) => Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        T('${r.review ? 'Ripasso completato' : 'Allenamento completato'}: ${r.ok} su ${r.tot} (${r.tot == 0 ? 0 : jsRound(100 * r.ok / r.tot)}%) in ${r.minutes} ${r.minutes == 1 ? 'minuto' : 'minuti'}',
            size: Txt.title, weight: Weight.heavy, color: context.c.good),
        const SizedBox(height: Gap.s),
        for (final (b, [ok, tot]) in r.rows)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: Gap.xs),
              child: Ends(
                icon: Icon(blockIcon(b), size: IconSize.medium, color: context.c.accent),
                T(b.title, size: Txt.body),
                T(tot > 0 ? '$ok su $tot' : 'saltato', size: Txt.body, weight: Weight.heavy, color: tot > 0 ? context.c.primary : context.c.muted),
              )),
      ]));
}

/// Allenamento in corso: barra in alto, esercizio sotto.
class DailyPage extends StatefulWidget {
  const DailyPage(this.session, {super.key});
  final DailySession session;
  @override
  State<DailyPage> createState() => DailyPageState();
}

class DailyPageState extends State<DailyPage> {
  DailySession get session => widget.session;
  bool _leaving = false;

  @override
  void dispose() {
    session.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    final nav = Navigator.of(context);
    session.hold();
    final ok = session.result != null ||
        session.fraction == 0 ||
        await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                        backgroundColor: context.c.card,
                        title: const T('Interrompere l\'allenamento?', size: Txt.title, weight: Weight.heavy),
                        content: const T('Le risposte già date restano nei progressi, ma il giorno non conta come completato.', size: Txt.body),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context, true), child: const T('Interrompi')),
                          TextButton(onPressed: () => Navigator.pop(context, false), child: const T('Continua')),
                        ])) ==
            true;
    if (!ok || !mounted || _leaving) return;
    setState(() => _leaving = true);
    session.hold();
    nav.pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: _leaving,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : _leave(),
      child: ListenableBuilder(
          listenable: session,
          builder: (context, _) {
            final s = session, r = s.result, e = s.exercise;
            return Scaffold(
                appBar: AppBar(leading: IconButton(tooltip: tr('Chiudi'), icon: const Icon(Icons.close), onPressed: _leave), title: T(r != null ? 'Risultato' : s.block.title)),
                body: SafeArea(
                    top: false,
                    child: r != null
                        ? ListView(padding: const EdgeInsets.all(Gap.l), children: [
                            ResultPanel(r),
                            const SizedBox(height: Gap.l),
                            PrimaryButton('Fatto', icon: Icons.check, onTap: _leave),
                          ])
                        : e == null
                            ? const SizedBox()
                            : ExerciseView(e, key: ObjectKey(e), header: _bar(context))));
          }));

  Widget _bar(BuildContext context) => Column(children: [
        Ends(
          T('Blocco ${session.i + 1} di ${session.blocks.length} · ${session.done}/${session.block.n}', size: Txt.small, weight: Weight.strong, color: context.c.secondary),
          Pill(session.full ? (session.i == session.blocks.length - 1 ? 'Vedi il risultato' : 'Prossimo blocco') : 'Salta blocco', on: session.full, onTap: session.skip),
        ),
        const SizedBox(height: Gap.s),
        Semantics(
            label: tr('Avanzamento'),
            value: '${(session.fraction * 100).round()}%',
            child: ClipRRect(borderRadius: Radii.small, child: LinearProgressIndicator(minHeight: 8, value: session.fraction, color: context.c.accent, backgroundColor: context.c.hover))),
      ]);
}
