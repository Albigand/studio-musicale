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
import 'theme.dart';
import 'widgets.dart';

/// Contenuto in alto, comandi in basso (zona del pollice); se non c'è spazio scorre tutto.
class TopBottom extends StatelessWidget {
  const TopBottom({super.key, required this.top, required this.bottom});
  final List<Widget> top, bottom;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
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
                  padding: const EdgeInsets.only(top: 12),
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
              Text(
                value,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: T(label, size: 11, color: context.c.secondary),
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
      Tone.success => emerald,
      Tone.error => red,
      _ => null,
    };
    return Semantics(
      liveRegion: true,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: color?.withValues(alpha: 0.14) ?? context.c.control,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color?.withValues(alpha: 0.6) ?? context.c.border),
        ),
        child: Row(
          children: [
            if (color != null) ...[Icon(tone == Tone.success ? Icons.check_circle : Icons.cancel, color: tone == Tone.success ? context.c.good : context.c.bad, size: 22), const SizedBox(width: 10)],
            Expanded(
              child: Rich(
                message,
                align: color == null ? TextAlign.center : TextAlign.start,
                style: TextStyle(fontSize: 14, height: 1.35, fontWeight: FontWeight.w500, color: context.c.primary),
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
          const SizedBox(height: 10),
          if (e is IntervalsExercise && e.level == null) ...[
            Pills<bool>(items: const {true: 'Trova sullo Strumento', false: 'Riconosci Bicordo'}, value: e.find, onPick: e.setMode, color: indigo, label: 'Sotto-modalità intervalli'),
            const SizedBox(height: 10),
          ],
          Feedback2(e.tone, e.message),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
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
            MineExercise() => [if (e.q!.neck != null) Padding(padding: const EdgeInsets.only(top: 12), child: NeckFigure(e.q!.neck!))],
            _ => const <Widget>[],
          },
        ],
        bottom: [
          if (e is PitchExercise) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                tr(_caption(e)),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: context.c.secondary),
              ),
            ),
            InstrumentView(instrument: e.instrument, notes: e.setup.notes, marks: e.marks, disabled: e.disabledKeys, previous: PreviousNote.on ? e.previous : null, onPress: e.press),
          ],
          if (e is IntervalsExercise && !e.find) ...[
            const SizedBox(height: 12),
            ChoiceGrid(
              children: [for (final t in e.setup.intervals) ChoiceCard(title: t.name, badge: t.symbol, mark: e.choices[t.id], onTap: () => e.guess(t))],
            ),
          ],
          if (e is ChordsExercise) ...[
            const SizedBox(height: 12),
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
        padding: const EdgeInsets.only(top: 10),
        child: Tap(
          onTap: () => e.hear(e.previous!),
          border: const Color(0xFF818CF8),
          child: Text(
            '${tr('Prima era')} ${midiName(e.previous!)} ▸',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.c.primary),
          ),
        ),
      ),
  ];

  List<Widget> _melody(BuildContext context, MelodyExercise e) => [
    const SizedBox(height: 12),
    Semantics(
      container: true,
      label: tr('Le note della melodia'),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (i, m) in e.slots.indexed)
            Container(
              constraints: const BoxConstraints(minWidth: 46),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              decoration: BoxDecoration(
                color: e.solved || e.locked[i] ? emerald.withValues(alpha: 0.18) : context.c.well,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  width: 2,
                  color: e.solved || e.locked[i]
                      ? emerald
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
                  fontWeight: FontWeight.w800,
                  color: m == null && e.wrong[i] != null ? context.c.bad : context.c.primary,
                  decoration: m == null && e.wrong[i] != null ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
        ],
      ),
    ),
    const SizedBox(height: 10),
    Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 6,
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
      const SizedBox(height: 12),
      Row(
        children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: e.lit == i ? amber.withValues(alpha: 0.25) : context.c.well,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(width: 2, color: e.lit == i ? amber : context.c.subtle),
                ),
                child: Column(
                  children: [
                    Text(
                      c == null ? '${i + 1}' : c.degrees[i],
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: context.c.primary),
                    ),
                    Text(names?[i] ?? '?', style: TextStyle(fontSize: 12, color: context.c.secondary)),
                  ],
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 10),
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
          style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w700, color: color ?? c.secondary),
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
            icon: Row(mainAxisSize: MainAxisSize.min, children: [if (widget.options.contains(Opt.instrument)) InstrumentIcon(settings.instrument), const SizedBox(width: 4), const Icon(Icons.tune)]),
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
        padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + MediaQuery.paddingOf(context).bottom),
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
            const SizedBox(height: 8),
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
      ? Tap(label: widget.text, onTap: _tap, child: Icon(Icons.delete_outline, size: 20, color: context.c.primary))
      : Pill(_ask != null ? widget.confirm : widget.text, on: _ask != null, color: const Color(0xFFDC2626), icon: const Icon(Icons.delete_outline), onTap: _tap);
}

class InstrumentPicker extends StatelessWidget {
  const InstrumentPicker({super.key, required this.value, required this.onPick});
  final String? value;
  final void Function(String) onPick;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [for (final i in instruments.values) Pill(i.name, icon: InstrumentIcon(i.id, size: 20), on: i.id == value, onTap: () => onPick(i.id))],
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
