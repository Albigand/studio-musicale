import 'dart:async';

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/music.dart';
import '../core/progress.dart';
import '../core/settings.dart';
import '../features/exercise.dart';
import '../features/pitch.dart';
import '../features/pulse.dart';
import '../features/rhythm.dart';
import '../features/voice.dart';
import 'instrument.dart';
import 'pulse_view.dart';
import 'rhythm_view.dart';
import 'voice_view.dart';
import '../theme/theme.dart';
import 'widgets.dart';

/// Contenuto in alto, comandi in basso (zona del pollice); se non c'è spazio scorre tutto.
class TopBottom extends StatelessWidget {
  const TopBottom({super.key, required this.top, required this.bottom});
  final List<Widget> top, bottom;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.m, Gap.s, Gap.m, Gap.m),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: (box.maxHeight - 20).clamp(0, double.infinity)),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 720, minHeight: (box.maxHeight - 20).clamp(0, double.infinity)),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(mainAxisSize: MainAxisSize.min, children: top),
                Padding(
                  padding: const EdgeInsets.only(top: Gap.m),
                  child: Column(mainAxisSize: MainAxisSize.min, children: bottom),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Punteggio, serie, record e precisione in una riga.
class StatsLine extends StatelessWidget {
  const StatsLine({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: stats,
    builder: (context, _) {
      Widget cell(String label, String value, Color color) => Expanded(
        child: MergeSemantics(
          child: Column(
            children: [
              T(value, raw: true, size: Txt.heading, weight: Weight.heavy, color: color),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: T(label, size: Txt.micro, color: context.c.secondary),
              ),
            ],
          ),
        ),
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cell('Punteggio', '${stats.score}', context.c.primary),
          cell('Serie Attuale', '${stats.streak}', context.c.accent),
          cell('Record Serie', '${stats.bestStreak}', context.c.good),
          cell('Precisione', stats.accuracy, context.c.primary),
        ],
      );
    },
  );
}

/// Messaggio dell'esercizio, letto anche dai lettori di schermo.
class Feedback2 extends StatelessWidget {
  const Feedback2(this.tone, this.message, {super.key});
  final Tone tone;
  final String message;
  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      Tone.success => context.c.good,
      Tone.error => context.c.bad,
      _ => null,
    };
    return Semantics(
      liveRegion: true,
      child: AnimatedContainer(
        duration: Motion.quick,
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: Touch.main),
        padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: Gap.s),
        decoration: BoxDecoration(
          color: color?.withValues(alpha: 0.14) ?? context.c.control,
          borderRadius: Radii.control,
          border: Border.all(color: color?.withValues(alpha: 0.6) ?? context.c.border),
        ),
        child: Row(
          children: [
            if (color != null) ...[Icon(tone == Tone.success ? Icons.check_circle : Icons.cancel, color: color, size: IconSize.large), const SizedBox(width: Gap.s)],
            Expanded(
              child: Rich(
                message,
                align: color == null ? TextAlign.center : TextAlign.start,
                style: TextStyle(fontSize: Txt.body, height: 1.35, color: context.c.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Schermata di un esercizio, qualunque sia: la usano la sezione Allena e il programma del giorno.
class ExerciseView extends StatelessWidget {
  const ExerciseView(this.exercise, {super.key, this.header = const StatsLine()});
  final Exercise exercise;
  final Widget header;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: exercise,
    builder: (context, _) {
      final e = exercise;
      if (e is RhythmExercise) return RhythmView(e, header: header);
      if (e is PulseExercise) return PulseView(e, header: header);
      if (e is VoiceExercise) return VoiceView(e, header: header);
      return TopBottom(
        top: [
          header,
          const SizedBox(height: Gap.s),
          if (e is IntervalsExercise && e.level == null) ...[
            Pills<bool>(items: const {true: 'Trova sullo Strumento', false: 'Riconosci Bicordo'}, value: e.find, onPick: e.setMode, color: indigo, label: 'Sotto-modalità intervalli'),
            const SizedBox(height: Gap.s),
          ],
          Feedback2(e.tone, e.message),
          const SizedBox(height: Gap.s),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Gap.s,
            runSpacing: Gap.s,
            children: [
              PrimaryButton(e.playLabel, onTap: e.play, busy: e.busy),
              if (e is PitchExercise && e.canArpeggiate) SecondaryButton('Arpeggia', icon: Icons.format_list_bulleted, onTap: e.arpeggio),
              if (e is PitchExercise && e is! IntervalsExercise) SecondaryButton('Riferimento (${midiName(e.setup.reference)})', icon: Icons.play_circle_outline, onTap: e.reference),
              SecondaryButton(e.nextLabel, icon: Icons.chevron_right, highlight: e.tone != Tone.neutral, onTap: () => e.next(byButton: true)),
            ],
          ),
          ...switch (e) {
            NotesExercise() => _previous(context, e),
            MelodyExercise() => _melody(context, e),
            CadenceExercise() => _cadenceSteps(context, e),
            MineExercise() => [if (e.q!.neck != null) Padding(padding: const EdgeInsets.only(top: Gap.m), child: NeckFigure(e.q!.neck!))],
            _ => const <Widget>[],
          },
        ],
        bottom: [
          if (e is PitchExercise) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.s),
              child: Text(
                tr(_caption(e)),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: Txt.caption, color: context.c.secondary),
              ),
            ),
            InstrumentView(instrument: e.instrument, notes: e.setup.notes, marks: e.marks, disabled: e.disabledKeys, previous: PreviousNote.on ? e.previous : null, onPress: e.press),
          ],
          if (e is IntervalsExercise && !e.find) ...[
            const SizedBox(height: Gap.m),
            ChoiceGrid(
              children: [for (final t in e.setup.intervals) ChoiceCard(title: t.name, badge: t.symbol, mark: e.choices[t.id], onTap: () => e.guess(t))],
            ),
          ],
          if (e is ChordsExercise) ...[
            const SizedBox(height: Gap.m),
            ChoiceGrid(
              children: [
                for (final t in e.setup.chords) ChoiceCard(title: t.name, sub: 'Gradi: ${t.formula}', badge: '${pcName(e.target!.root)}${t.symbol}', mark: e.choices[t.id], onTap: () => e.guess(t)),
              ],
            ),
          ],
          if (e is CadenceExercise)
            ChoiceGrid(
              minWidth: 230,
              children: [for (final c in e.options) ChoiceCard(title: c.roman, rawTitle: true, sub: c.name, mark: e.choices[c.seq], onTap: () => e.guess(c))],
            ),
          if (e is MineExercise)
            ChoiceGrid(
              minWidth: 130,
              children: [for (final (i, c) in e.q!.choices.indexed) ChoiceCard(title: c.label, sub: c.sub, mark: e.choices[i], onTap: () => e.guess(i))],
            ),
        ],
      );
    },
  );

  static String _caption(PitchExercise e) {
    final from = midiName(e.setup.reference), r = '$from – ${midiName(e.setup.reference + e.setup.span)}', d = e.difficulty;
    return switch (e) {
      MelodyExercise() => 'Suona qui la melodia che hai sentito ($r)',
      IntervalsExercise() => () {
        final sub = e.find ? 'Trova sullo Strumento' : 'Riconosci Bicordo';
        return switch (d) {
          'easy' => 'Intervalli ($sub · Facile): iii, III, IV, V, VIII ($r)',
          'medium' => 'Intervalli ($sub · Medio): + II, VI, VII ($r)',
          _ => 'Intervalli ($sub · Difficile): Tutti i 12 intervalli cromatici ($r)',
        };
      }(),
      ChordsExercise() => switch (d) {
        'easy' => 'Accordi (Facile): Triadi Maggiore vs Minore ($r)',
        'medium' => 'Accordi (Medio): Triadi Mag, Min, Dim, Aug e Sus4 ($r)',
        _ => 'Accordi (Difficile): Triadi + Quadriadi di Settima 7, maj7, m7 ($r)',
      },
      _ => switch (d) {
        'easy' => 'Modalità Facile: Scala Maggiore di $from ($r)',
        'medium' => 'Modalità Medio: Tutte le 12 note cromatiche ($r)',
        _ => 'Modalità Difficile: 2 ottave cromatiche ($r)',
      },
    };
  }

  List<Widget> _previous(BuildContext context, NotesExercise e) => [
    if (PreviousNote.on && e.previous != null)
      Padding(
        padding: const EdgeInsets.only(top: Gap.s),
        child: Tap(
          onTap: () => e.hear(e.previous!),
          border: Stage.ahead,
          child: Text(
            '${tr('Prima era')} ${midiName(e.previous!)} ▸',
            style: TextStyle(fontSize: Txt.small, fontWeight: Weight.strong, color: context.c.primary),
          ),
        ),
      ),
  ];

  List<Widget> _melody(BuildContext context, MelodyExercise e) => [
    const SizedBox(height: Gap.m),
    Semantics(
      container: true,
      label: tr('Le note della melodia'),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: Gap.s,
        runSpacing: Gap.s,
        children: [
          for (final (i, m) in e.slots.indexed)
            Container(
              constraints: const BoxConstraints(minWidth: 46),
              padding: const EdgeInsets.symmetric(horizontal: Gap.s, vertical: Gap.s),
              decoration: BoxDecoration(
                color: e.solved || e.locked[i] ? goodTint : context.c.well,
                borderRadius: Radii.control,
                border: Border.all(
                  width: 2,
                  color: e.solved || e.locked[i]
                      ? context.c.good
                      : i == e.cursor
                      ? amber
                      : context.c.subtle,
                ),
              ),
              child: Text(
                m != null
                    ? midiName(m)
                    : e.wrong[i] != null
                    ? midiName(e.wrong[i]!)
                    : '?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: Weight.heavy,
                  color: m == null && e.wrong[i] != null ? context.c.bad : context.c.primary,
                  decoration: m == null && e.wrong[i] != null ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
        ],
      ),
    ),
    const SizedBox(height: Gap.s),
    Wrap(
      alignment: WrapAlignment.center,
      spacing: Gap.s,
      runSpacing: Gap.s,
      children: [
        Pill('Cancella', icon: const Icon(Icons.backspace_outlined), onTap: e.solved ? null : e.undo),
        Pill('Ascolta la mia', icon: const Icon(Icons.play_arrow), onTap: e.playMine),
        if (e.canSolve) Pill('Soluzione', icon: const Icon(Icons.lightbulb_outline), onTap: e.solve),
      ],
    ),
  ];

  List<Widget> _cadenceSteps(BuildContext context, CadenceExercise e) {
    final c = e.shown, names = c == null ? null : cadenceChordNames(c, settings.rootPc);
    return [
      const SizedBox(height: Gap.m),
      Row(
        children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: AnimatedContainer(
                duration: Motion.quick,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: Gap.s),
                decoration: BoxDecoration(
                  color: e.lit == i ? amberTint : context.c.well,
                  borderRadius: Radii.control,
                  border: Border.all(width: 2, color: e.lit == i ? amber : context.c.subtle),
                ),
                child: Column(
                  children: [
                    Text(
                      c == null ? '${i + 1}' : c.degrees[i],
                      style: TextStyle(fontSize: Txt.title, fontWeight: Weight.heavy, color: context.c.primary),
                    ),
                    Text(names?[i] ?? '?', style: TextStyle(fontSize: Txt.caption, color: context.c.secondary)),
                  ],
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: Gap.s),
      Pill('Fammi sentire solo il basso', icon: const Icon(Icons.music_note), onTap: e.bassOnly),
    ];
  }
}

/// Manico in miniatura con un punto acceso: "che nota è qui?".
class NeckFigure extends StatelessWidget {
  const NeckFigure(this.neck, {super.key});
  final ({List<int> open, bool bowed, int string, int fret}) neck;
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: tr('Corda ${neck.open.length - neck.string}, tasto ${neck.fret}'),
    child: SizedBox(
      height: 26.0 + neck.open.length * 20,
      width: double.infinity,
      child: CustomPaint(painter: _NeckPainter(neck, context.c)),
    ),
  );
}

class _NeckPainter extends CustomPainter {
  _NeckPainter(this.neck, this.c);
  final ({List<int> open, bool bowed, int string, int fret}) neck;
  final Palette c;
  @override
  void paint(Canvas canvas, Size size) {
    final n = neck.open.length, cols = neck.bowed ? 7 : 12, left = 34.0, w = (size.width - left - 8) / cols, h = (size.height - 22) / n;
    final line = Paint()
      ..color = c.muted
      ..strokeWidth = 1.5;
    double y(int s) => (n - 1 - s + 0.5) * h;
    void text(String t, Offset at, [Color? color]) {
      final p = TextPainter(
        text: TextSpan(
          text: t,
          style: TextStyle(fontFamily: 'Inter', fontSize: Txt.micro, fontWeight: Weight.strong, color: color ?? c.secondary),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(canvas, at - Offset(p.width / 2, p.height / 2));
      p.dispose();
    }

    for (var s = 0; s < n; s++) {
      canvas.drawLine(Offset(left, y(s)), Offset(size.width - 8, y(s)), line);
      text(pcName(neck.open[s]), Offset(15, y(s)));
    }
    for (var f = 0; f <= cols; f++) {
      canvas.drawLine(
        Offset(left + f * w, y(n - 1)),
        Offset(left + f * w, y(0)),
        Paint()
          ..color = c.muted
          ..strokeWidth = f == 0
              ? 4
              : neck.bowed
              ? 0.4
              : 1.2,
      );
      if (f > 0) text('$f', Offset(left + (f - 0.5) * w, size.height - 9));
    }
    final at = Offset(neck.fret == 0 ? left : left + (neck.fret - 0.5) * w, y(neck.string));
    canvas.drawCircle(at, 9, Paint()..color = amber);
    canvas.drawCircle(
      at,
      9,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = c.primary,
    );
  }

  @override
  bool shouldRepaint(_NeckPainter old) => old.neck != neck || old.c != c;
}

/// Pagina con un esercizio: lo crea all'ingresso, lo chiude all'uscita e segue le impostazioni.
class ExercisePage extends StatefulWidget {
  const ExercisePage({super.key, required this.title, required this.create, this.options = const {}});
  final String title;
  final Exercise Function() create;
  final Set<Opt> options;
  @override
  State<ExercisePage> createState() => _ExercisePageState();
}

/// Descrive ciò che, cambiando, richiede una domanda nuova.
String exerciseSetup() =>
    [settings.instrument, Strings.count(settings.instrument), settings.difficulty, settings.rootPc, settings.octave, settings.player.id, Strings.count(settings.player.id)].join('|');

class _ExercisePageState extends State<ExercisePage> {
  late final Exercise e = widget.create();
  late String _setup;

  void _changed() {
    final s = exerciseSetup();
    if (s == _setup) {
      e.relabel();
    } else {
      _setup = s;
      e.reconfigure();
      _setup = exerciseSetup(); // l'ottava può essere stata riportata nei limiti
    }
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    e.next(autoPlay: e is! VoiceExercise); // la voce aspetta: prima si legge, poi si canta
    _setup = exerciseSetup();
    settings.addListener(_changed);
  }

  @override
  void dispose() {
    settings.removeListener(_changed);
    e.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, _) => didPop ? e.pause() : null, // zitto subito, non a fine animazione
    child: Scaffold(
      appBar: AppBar(
        title: T(widget.title),
        actions: [
          IconButton(
            tooltip: tr('Opzioni'),
            onPressed: () => showOptions(context, widget.options, e),
            icon: Row(mainAxisSize: MainAxisSize.min, children: [if (widget.options.contains(Opt.instrument)) InstrumentIcon(settings.instrument), const SizedBox(width: Gap.xs), const Icon(Icons.tune)]),
          ),
        ],
      ),
      body: SafeArea(top: false, child: ExerciseView(e)),
    ),
  );
}

enum Opt { difficulty, root, octave, instrument, previous }

/// Foglio con le opzioni dell'esercizio.
Future<void> showOptions(BuildContext context, Set<Opt> options, Exercise? e) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) {
      final setup = e is PitchExercise ? e.setup : null;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Gap.l, 0, Gap.l, Gap.xl + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (options.contains(Opt.difficulty))
              LabeledRow(
                'Livello di difficoltà',
                child: Pills<String>(
                  align: WrapAlignment.start,
                  items: const {'easy': 'Facile', 'medium': 'Medio', 'hard': 'Difficile'},
                  value: settings.difficulty,
                  onPick: (v) => settings.update(() => settings.difficulty = v),
                ),
              ),
            if (options.contains(Opt.instrument)) ...[
              LabeledRow(
                'Strumento',
                child: InstrumentPicker(value: settings.instrument, onPick: settings.setInstrument),
              ),
              StringsPicker(settings.instrument),
            ],
            if (options.contains(Opt.root))
              LabeledRow(
                'Tonica',
                child: RootPicker(value: settings.rootPc, onPick: (v) => settings.update(() => settings.rootPc = v)),
              ),
            if (options.contains(Opt.octave) && setup != null)
              LabeledRow(
                'Ottava',
                child: Stepper2(
                  value: '${midiName(setup.reference)} – ${midiName(setup.reference + setup.span)}',
                  less: 'Abbassa di un\'ottava',
                  more: 'Alza di un\'ottava',
                  onLess: settings.octave > setup.octaveBounds.min ? () => settings.update(() => settings.octave--) : null,
                  onMore: settings.octave < setup.octaveBounds.max ? () => settings.update(() => settings.octave++) : null,
                ),
              ),
            if (options.contains(Opt.previous))
              StatefulBuilder(
                builder: (context, set) => SwitchRow(
                  'Mostra la nota precedente',
                  value: PreviousNote.on,
                  onChanged: (v) {
                    set(() => PreviousNote.on = v);
                    e?.refresh();
                  },
                ),
              ),
            const SizedBox(height: Gap.s),
            ConfirmButton('Azzera statistiche', onConfirm: () => stats.restore(null)),
          ],
        ),
      );
    },
  ),
);

/// Pulsante che chiede conferma cambiando scritta, come sul sito. Dopo qualche secondo ci ripensa da solo.
class ConfirmButton extends StatefulWidget {
  const ConfirmButton(this.text, {super.key, required this.onConfirm, this.confirm = 'Sicuro?', this.compact = false});
  final String text, confirm;
  final VoidCallback onConfirm;

  /// Solo il cestino, finché non lo si tocca.
  final bool compact;
  @override
  State<ConfirmButton> createState() => _ConfirmButtonState();
}

class _ConfirmButtonState extends State<ConfirmButton> {
  Timer? _ask;
  void _tap() {
    final sure = _ask != null;
    _ask?.cancel();
    setState(() => _ask = sure ? null : Timer(const Duration(seconds: 6), () => setState(() => _ask = null)));
    if (sure) widget.onConfirm();
  }

  @override
  void dispose() {
    _ask?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.compact && _ask == null
      ? Tap(label: widget.text, onTap: _tap, child: Icon(Icons.delete_outline, size: IconSize.medium, color: context.c.primary))
      : Pill(_ask != null ? widget.confirm : widget.text, on: _ask != null, color: badFill, icon: const Icon(Icons.delete_outline), onTap: _tap);
}

class InstrumentPicker extends StatelessWidget {
  const InstrumentPicker({super.key, required this.value, required this.onPick});
  final String? value;
  final void Function(String) onPick;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Gap.s,
    runSpacing: Gap.s,
    children: [for (final i in instruments.values) Pill(i.name, icon: InstrumentIcon(i.id, size: IconSize.medium), on: i.id == value, onTap: () => onPick(i.id))],
  );
}

/// Numero di corde, solo per gli strumenti che ne prevedono più d'uno.
class StringsPicker extends StatelessWidget {
  const StringsPicker(this.instrument, {super.key, this.label = 'Corde:'});
  final String? instrument;
  final String label;
  @override
  Widget build(BuildContext context) {
    final counts = Strings.counts(instrument);
    if (counts.length < 2) return const SizedBox();
    return LabeledRow(
      label,
      child: Pills<int>(
        align: WrapAlignment.start,
        raw: true,
        items: {for (final n in counts) n: '$n'},
        value: Strings.count(instrument),
        onPick: (n) => settings.update(() => Strings.set(instrument!, n)),
      ),
    );
  }
}

class RootPicker extends StatelessWidget {
  const RootPicker({super.key, required this.value, required this.onPick});
  final int value;
  final void Function(int) onPick;
  @override
  Widget build(BuildContext context) => Pills<int>(align: WrapAlignment.start, raw: true, items: {for (var i = 0; i < 12; i++) i: pcName(i)}, value: value, onPick: onPick);
}

/// Colore del livello raggiunto su un argomento.
Color levelColor(BuildContext context, TopicStat t) => t.now >= 0.8
    ? context.c.good
    : t.now >= 0.5
    ? context.c.accent
    : context.c.bad;
