import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../features/lesson.dart';
import '../lessons/draw.dart' show sheetW, sheetH;
import '../lessons/frame.dart';
import '../lessons/scene.dart';
import 'lessons_tab.dart';
import 'shell.dart';
import '../theme/theme.dart';
import 'widgets.dart';

class LessonPage extends StatefulWidget {
  const LessonPage(this.lesson, {super.key});
  final Lesson lesson;
  @override
  State<LessonPage> createState() => LessonPageState();
}

class LessonPageState extends State<LessonPage> {
  late final player = LessonPlayer(widget.lesson)..play();
  Duration _before = Duration.zero;
  // non quello del mixin: si ferma quando un'altra pagina copre questa, cioè a schermo intero
  late final Ticker _ticker = Ticker((now) {
    player.tick((now - _before).inMicroseconds / 1e6);
    _before = now;
  });

  @override
  void initState() {
    super.initState();
    player.addListener(_sync);
    _sync();
  }

  void _sync() {
    if (player.playing == _ticker.isActive) return;
    _before = Duration.zero;
    player.playing ? _ticker.start() : _ticker.stop();
  }

  @override
  void dispose() {
    player.removeListener(_sync);
    _ticker.dispose();
    player.dispose();
    super.dispose();
  }

  void _move(int by) {
    final l = lessons.list, i = l.indexOf(player.lesson);
    player.open(l[(i + by) % l.length]);
  }

  void _try() {
    final go = player.lesson.go;
    player.pause();
    if (go == 'daily') {
      shellTab.value = 0;
      Navigator.of(context).popUntil((r) => r.isFirst);
    } else {
      openPage(context, sectionOf(go).build());
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
      onPopInvokedWithResult: (didPop, _) => didPop ? player.pause() : null,
      child: ListenableBuilder(
          listenable: Listenable.merge([player, lessons]),
          builder: (context, _) {
            final l = player.lesson, code = player.lang;
            return Scaffold(
                appBar: AppBar(title: T(lessonCategories[l.category]!)),
                body: KeepAwake(
                    on: player.playing,
                    child: SafeArea(top: false, bottom: false, child: LayoutBuilder(
                        builder: (context, box) => Center(
                            child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 720),
                                child: ListView(padding: EdgeInsets.fromLTRB(Gap.l, 0, Gap.l, Gap.xxl + MediaQuery.paddingOf(context).bottom), children: [
                                  Center(child: ConstrainedBox(constraints: BoxConstraints(maxHeight: (box.maxHeight - 116 - MediaQuery.paddingOf(context).bottom).clamp(240, 900)), child: ClipRRect(borderRadius: Radii.card, child: LessonVideo(player)))),
                                  LessonControls(player, onFull: () => _full(context)),
                                  if (player.silent)
                                    Padding(padding: const EdgeInsets.only(bottom: Gap.s), child: T('L\'audio di questa lezione non si apre. Intanto puoi seguire i sottotitoli.', size: Txt.small, color: context.c.accent)),
                                  Semantics(header: true, child: Text(l.title(code), style: TextStyle(fontSize: Txt.heading, fontWeight: Weight.heavy, color: context.c.primary))),
                                  const SizedBox(height: Gap.m),
                                  Wrap(spacing: Gap.s, runSpacing: Gap.s, children: [
                                    Pill('Provalo subito', on: true, icon: const Icon(Icons.track_changes), onTap: _try),
                                    Pill('Precedente', icon: const Icon(Icons.chevron_left), onTap: () => _move(-1)),
                                    Pill('Successiva', icon: const Icon(Icons.chevron_right), onTap: () => _move(1)),
                                  ]),
                                  LabeledRow('Lingua dei video', child: Pills<String>(align: WrapAlignment.start, raw: true, items: I18n.languages, value: code, onPick: player.setLanguage)),
                                  const SectionTitle('Testo'),
                                  _Transcript(player),
                                ])))))));
          }));

  Future<void> _full(BuildContext context) async {
    // il video è verticale: di traverso sarebbe un francobollo
    unawaited(SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    await Navigator.of(context).push(PageRouteBuilder<void>(pageBuilder: (_, _, _) => _FullScreen(player), transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child)));
    unawaited(SystemChrome.setPreferredOrientations([]));
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  }
}

/// Testo della lezione: si tocca una frase per andarci.
class _Transcript extends StatefulWidget {
  const _Transcript(this.player);
  final LessonPlayer player;
  @override
  State<_Transcript> createState() => _TranscriptState();
}

class _TranscriptState extends State<_Transcript> {
  LessonPlayer get player => widget.player;
  late int _now = _scene();
  int _scene() => Scene.at(player.lesson, player.lang, player.time.value).i;

  /// Il tempo cambia a ogni fotogramma, la frase evidenziata ogni tanto.
  void _move() {
    if (_scene() != _now) setState(() => _now = _scene());
  }

  @override
  void initState() {
    super.initState();
    player.time.addListener(_move);
  }

  @override
  void dispose() {
    player.time.removeListener(_move);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
        final l = player.lesson, now = _now = _scene();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < l.scenes.length; i++)
            Semantics(
                button: true,
                selected: i == now,
                child: InkWell(
                    borderRadius: Radii.control,
                    onTap: () {
                      player.seek(l.start(player.lang, i) + 0.02);
                      if (!player.playing) player.play();
                    },
                    child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: Gap.s),
                        decoration: BoxDecoration(color: i == now ? amberTint : null, borderRadius: Radii.control),
                        child: Text(l.say(player.lang, i), style: TextStyle(fontSize: Txt.body, height: 1.4, color: i == now ? context.c.primary : context.c.secondary))))),
        ]);
  }
}

class LessonVideo extends StatelessWidget {
  const LessonVideo(this.player, {super.key});
  final LessonPlayer player;
  @override
  Widget build(BuildContext context) => AspectRatio(
      aspectRatio: sheetW / sheetH,
      child: Semantics(
          image: true,
          button: true,
          label: player.lesson.title(player.lang),
          hint: tr('Avvia o metti in pausa'),
          child: GestureDetector(
              onTap: player.toggle,
              child: Stack(fit: StackFit.expand, children: [
                RepaintBoundary(child: CustomPaint(painter: _Painter(player.lesson, player.lang, player.time, lessons.captions, MediaQuery.disableAnimationsOf(context)), isComplex: true, willChange: player.playing)),
                if (!player.playing)
                  Center(child: Container(width: 76, height: 76, decoration: const BoxDecoration(color: amber, shape: BoxShape.circle), child: const Icon(Icons.play_arrow_rounded, size: IconSize.hero, color: ink))),
              ]))));
}

class _Painter extends CustomPainter {
  _Painter(this.lesson, this.lang, this.time, this.captions, this.still) : super(repaint: time);
  final Lesson lesson;
  final String lang;
  final ValueNotifier<double> time;
  final bool captions, still;
  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..scale(size.width / sheetW, size.height / sheetH);
    drawFrame(canvas, lesson, lang, time.value, captions: captions, still: still);
  }

  @override
  bool shouldRepaint(_Painter old) => old.lesson != lesson || old.lang != lang || old.captions != captions || old.still != still;
}

class LessonControls extends StatefulWidget {
  const LessonControls(this.player, {super.key, required this.onFull, this.full = false});
  final LessonPlayer player;
  final VoidCallback onFull;
  final bool full;
  @override
  State<LessonControls> createState() => _LessonControlsState();
}

class _LessonControlsState extends State<LessonControls> {
  bool _resume = false;
  @override
  Widget build(BuildContext context) {
    final p = widget.player, color = widget.full ? paper : context.c.primary, small = TextStyle(fontSize: Txt.caption, fontWeight: Weight.heavy, color: color);
    return IconTheme(
        data: IconThemeData(color: color),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ValueListenableBuilder(
              valueListenable: p.time,
              builder: (context, t, _) => Row(children: [
                    const SizedBox(width: Gap.m),
                    Text(clockText(t), textScaler: TextScaler.noScaling, style: small),
                    Expanded(
                        child: Named('Posizione nel video', child: Slider(
                            semanticFormatterCallback: clockText,
                            max: p.duration,
                            value: t.clamp(0, p.duration),
                            onChangeStart: (_) {
                              _resume = p.playing;
                              p.pause();
                            },
                            onChanged: p.seek,
                            onChangeEnd: (_) => _resume ? p.play() : null))),
                    Text(clockText(p.duration), textScaler: TextScaler.noScaling, style: small),
                    const SizedBox(width: Gap.m),
                  ])),
          Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            IconButton(tooltip: tr('Sottotitoli'), isSelected: lessons.captions, color: color, icon: const Icon(Icons.closed_caption_disabled_outlined), selectedIcon: const Icon(Icons.closed_caption), onPressed: () => lessons.update(() => lessons.captions = !lessons.captions)),
            IconButton(tooltip: tr('Avvia o metti in pausa'), color: color, iconSize: 34, icon: Icon(p.playing ? Icons.pause : Icons.play_arrow), onPressed: p.toggle),
            IconButton(tooltip: tr('Velocità'), icon: Text('${decimal('${lessons.speed}'.replaceFirst('.0', ''))}×', textScaler: TextScaler.noScaling, style: small), onPressed: p.cycleSpeed),
            IconButton(tooltip: tr('Schermo intero'), color: color, icon: Icon(widget.full ? Icons.fullscreen_exit : Icons.fullscreen), onPressed: widget.onFull),
          ]),
        ]));
  }
}

class _FullScreen extends StatelessWidget {
  const _FullScreen(this.player);
  final LessonPlayer player;
  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: Stage.video,
      body: SafeArea(
          child: ListenableBuilder(
              listenable: Listenable.merge([player, lessons]),
              builder: (context, _) => Column(children: [
                    Expanded(child: Center(child: LessonVideo(player))),
                    LessonControls(player, full: true, onFull: () => Navigator.of(context).pop()),
                  ]))));
}
