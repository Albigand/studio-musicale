import 'package:flutter/material.dart';

import '../core/music.dart';
import '../core/settings.dart';
import '../features/pitch.dart';
import 'exercise_view.dart';
import 'shell.dart';
import '../theme/theme.dart';
import 'widgets.dart';

const genIcons = {
  'openString': Icons.music_note, 'fret': Icons.place_outlined, 'tuneCheck': Icons.tune, 'inversion': Icons.swap_vert, 'rootMove': Icons.moving, 'leap': Icons.height, //
  'transpose': Icons.description_outlined, 'subdiv': Icons.grid_view, 'tempo': Icons.timer_outlined,
};

String playerName(String id) => (data['players'][id]['name'] ?? instruments[id]!.name) as String;

/// Che strumento suoni: decide gli esercizi su misura e il programma del giorno.
class PlayerPicker extends StatelessWidget {
  const PlayerPicker({super.key, this.onPicked});
  final VoidCallback? onPicked;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: Gap.s, runSpacing: Gap.s, children: [
              for (final id in [...(data['players'] as Map).keys.cast<String>(), null])
                Pill(id == null ? 'Nessuno in particolare' : playerName(id), icon: InstrumentIcon(id ?? 'any', size: IconSize.medium), on: settings.player.id == id, onTap: () {
                  settings.setPlayer(id);
                  onPicked?.call();
                }),
            ]),
            StringsPicker(settings.player.id, label: 'Quante corde ha?'),
          ]));
}

class MinePage extends StatelessWidget {
  const MinePage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
          listenable: settings,
          builder: (context, _) => SubPage('Il Mio Strumento', children: [
                const SectionTitle('Che strumento suoni?'),
                const PlayerPicker(),
                const SizedBox(height: Gap.s),
                T('Serve a scegliere gli esercizi giusti per te e il programma del giorno.', size: Txt.caption, color: context.c.muted),
                const SectionTitle('Esercizi su misura'),
                for (final g in settings.player.gens)
                  SectionTile(
                      icon: Icon(genIcons[g]),
                      title: data['generators'][g]['title'],
                      info: data['generators'][g]['info'],
                      onTap: () => openPage(context, ExercisePage(title: data['generators'][g]['title'], create: () => MineExercise(gen: g), options: const {Opt.difficulty}))),
              ]));
}
