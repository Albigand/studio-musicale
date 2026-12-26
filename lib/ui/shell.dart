import 'package:flutter/material.dart';

import '../audio/synth.dart';
import '../core/i18n.dart';
import '../core/util.dart';
import '../features/metro.dart';
import '../features/pitch.dart';
import '../features/pulse.dart';
import '../features/rhythm.dart';
import '../features/voice.dart';
import 'exercise_view.dart';
import 'metro_page.dart';
import 'settings_page.dart';
import 'lessons_tab.dart';
import 'mine_page.dart';
import 'theme.dart';
import 'today_tab.dart';
import 'tuner_page.dart';
import 'widgets.dart';

/// Una sezione dell'app: titolo del sito, icona, spiegazione e pagina.
class Section {
  const Section(this.id, this.title, this.icon, this.info, this.build);
  final String id, title, info;
  final IconData icon;
  final Widget Function() build;
}

final sections = <String, List<Section>>{
  'Su misura': [
    Section('mine', 'Il Mio Strumento', Icons.person_outline, 'esercizi pensati per quello che suoni.', MinePage.new),
  ],
  'Altezza': [
    Section('notes', 'Note Singole', Icons.music_note, 'ascolta una nota e trovala sullo strumento.',
        () => ExercisePage(title: 'Note Singole', create: NotesExercise.new, options: Opt.values.toSet())),
    Section('intervals', 'Intervalli', Icons.height, 'trova la distanza richiesta oppure riconosci due note suonate insieme.',
        () => ExercisePage(title: 'Intervalli', create: IntervalsExercise.new, options: const {Opt.difficulty, Opt.root, Opt.octave, Opt.instrument})),
    Section('chords', 'Accordi', Icons.piano, 'distingui maggiore, minore, diminuito, settime…',
        () => ExercisePage(title: 'Accordi', create: ChordsExercise.new, options: const {Opt.difficulty, Opt.root, Opt.octave, Opt.instrument})),
    Section('melody', 'Dettato Melodico', Icons.queue_music, 'ascolta una melodia e ricostruiscila sullo strumento.',
        () => ExercisePage(title: 'Dettato Melodico', create: MelodyExercise.new, options: const {Opt.difficulty, Opt.root, Opt.octave, Opt.instrument})),
    Section('cadence', 'Giri di Accordi', Icons.replay, 'riconosci i giri più usati nelle canzoni.',
        () => ExercisePage(title: 'Giri di Accordi', create: CadenceExercise.new, options: const {Opt.difficulty, Opt.root, Opt.instrument})),
  ],
  'Ritmo': [
    Section('rhythm', 'Ritmi', Icons.donut_large, 'guarda la forma dei ritmi, riconoscili a orecchio, ricostruiscili e suonali a tempo.',
        () => ExercisePage(title: 'Ritmi', create: RhythmExercise.new, options: const {Opt.difficulty})),
    Section('pulse', 'Dal Ritmo alla Nota', Icons.blur_circular, 'accelera un battito finché diventa una nota, e due ritmi finché diventano un intervallo.',
        () => ExercisePage(title: 'Dal Ritmo alla Nota', create: PulseExercise.new, options: const {Opt.difficulty})),
  ],
  'Voce': [
    Section('vocal', 'Intonazione Voce', Icons.mic_none, 'canta note, intervalli, scale e melodie: il grafico ti mostra se sei intonato.',
        () => ExercisePage(title: 'Intonazione Voce', create: VoiceExercise.new, options: const {Opt.difficulty, Opt.root, Opt.octave, Opt.instrument})),
  ],
  'Strumenti': [
    Section('metro', 'Metronomo', Icons.timer_outlined, 'imposta i BPM o battili tu. Suona poliritmie e i ritmi che disegni.', MetroPage.new),
    Section('tuner', 'Accordatore', Icons.speed, 'col microfono, oppure a orecchio con le note di riferimento.', TunerPage.new),
  ],
};

Section sectionOf(String id) => sections.values.expand((l) => l).firstWhere((s) => s.id == id);
Future<void> openPage(BuildContext context, Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

/// Scheda aperta in basso: 0 Oggi, 1 Allena, 2 Lezioni, 3 Strumenti.
final shellTab = ValueNotifier<int>(0);

/// Le schede in basso. Uscendo dall'app ogni suono si ferma (il metronomo decide da sé).
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  bool _lessons = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      synth.flush();
      metro.background(true);
      if (!metro.playing) synth.out.foreground(false);
    } else if (state == AppLifecycleState.resumed) {
      synth.out.foreground(true);
      metro.background(false);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(valueListenable: shellTab, builder: (context, tab, _) => Scaffold(
        // le trenta copertine si disegnano solo quando si apre Lezioni, non all'avvio
        body: IndexedStack(index: tab, children: [const TodayTab(), const TrainTab(), (_lessons |= tab == 2) ? const LessonsTab() : const SizedBox(), const ToolsTab()]),
        bottomNavigationBar: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.1, child: NavigationBar(selectedIndex: tab, onDestinationSelected: (i) => shellTab.value = i, destinations: [
          NavigationDestination(icon: const Icon(Icons.today_outlined), selectedIcon: const Icon(Icons.today), label: tr('Oggi')),
          NavigationDestination(icon: const Icon(Icons.hearing_outlined), selectedIcon: const Icon(Icons.hearing), label: tr('Allena')),
          NavigationDestination(icon: const Icon(Icons.play_circle_outline), selectedIcon: const Icon(Icons.play_circle), label: tr('Lezioni')),
          NavigationDestination(icon: const Icon(Icons.speed_outlined), selectedIcon: const Icon(Icons.speed), label: tr('Strumenti')),
        ])),
      ));
}

/// Intestazione di una scheda, con le impostazioni sempre a portata.
class TabPage extends StatelessWidget {
  const TabPage({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
      bottom: false,
      child: Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
                Row(children: [
                  Expanded(child: Semantics(header: true, child: T(title, size: 26, weight: FontWeight.w800))),
                  IconButton(tooltip: tr('Impostazioni'), icon: const Icon(Icons.settings_outlined), onPressed: () => openPage(context, const SettingsPage())),
                ]),
                const SizedBox(height: 8),
                ...children,
              ]))));
}

/// Riga che apre una sezione.
class SectionTile extends StatelessWidget {
  const SectionTile({super.key, required this.icon, required this.title, this.info, required this.onTap, this.trailing});
  final Widget icon;
  final String title;
  final String? info;
  final Widget? trailing;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Tap(
          onTap: onTap,
          radius: 16,
          color: context.c.card,
          border: context.c.border,
          minHeight: 64,
          child: Row(children: [
            Container(width: 42, height: 42, alignment: Alignment.center, decoration: BoxDecoration(color: amber.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)), child: IconTheme(data: IconThemeData(color: context.c.accent, size: 24), child: icon)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              T(title, size: 15, weight: FontWeight.w800),
              if (info != null) Padding(padding: const EdgeInsets.only(top: 2), child: T(capital(tr(info!)), raw: true, size: 12, color: context.c.secondary)),
            ])),
            trailing ?? Icon(Icons.chevron_right, color: context.c.muted),
          ])));
}

class TrainTab extends StatelessWidget {
  const TrainTab({super.key});
  @override
  Widget build(BuildContext context) => TabPage(title: 'Allena', children: [
        for (final g in sections.entries)
          if (g.key != 'Strumenti') ...[SectionTitle(g.key), ...sectionTiles(context, g.value)],
      ]);
}

class ToolsTab extends StatelessWidget {
  const ToolsTab({super.key});
  @override
  Widget build(BuildContext context) => TabPage(title: 'Strumenti', children: sectionTiles(context, sections['Strumenti']!));
}

List<Widget> sectionTiles(BuildContext context, List<Section> l) => [for (final s in l) SectionTile(icon: Icon(s.icon), title: s.title, info: s.info, onTap: () => openPage(context, s.build()))];
