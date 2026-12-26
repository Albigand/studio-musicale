import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../features/lesson.dart';
import '../lessons/frame.dart';
import '../lessons/scene.dart';
import 'lesson_page.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

String clockText(double x) => '${x ~/ 60}:${(x % 60).floor().toString().padLeft(2, '0')}';

class LessonsTab extends StatefulWidget {
  const LessonsTab({super.key});
  @override
  State<LessonsTab> createState() => _LessonsTabState();
}

class _LessonsTabState extends State<LessonsTab> {
  String? _category;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: lessons,
      builder: (context, _) {
        final shown = [for (final l in lessons.list) if (_category == null || l.category == _category) l], seen = lessons.list.where((l) => lessons.seen.contains(l.id)).length;
        return TabPage(title: 'Lezioni', children: [
          T('Trenta piccoli video, uno alla volta: guarda, ascolta e poi provaci.', size: 13, color: context.c.secondary),
          if (seen > 0) Padding(padding: const EdgeInsets.only(top: 4), child: T('$seen di ${lessons.list.length} viste', size: 13, weight: FontWeight.w700, color: context.c.good)),
          const SizedBox(height: 10),
          Pills<String?>(align: WrapAlignment.start, items: {null: 'Tutte', ...lessonCategories}, value: _category, onPick: (v) => setState(() => _category = v)),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, box) {
            final columns = (box.maxWidth / 170).floor().clamp(2, 4), width = (box.maxWidth - (columns - 1) * 10) / columns;
            return Wrap(spacing: 10, runSpacing: 14, children: [for (final l in shown) SizedBox(width: width, child: _Card(l))]);
          }),
          const SizedBox(height: 14),
          T('La voce delle lezioni è sintetica, creata al computer.', size: 12, color: context.c.muted),
        ]);
      });
}

class _Card extends StatelessWidget {
  const _Card(this.l);
  final Lesson l;
  @override
  Widget build(BuildContext context) {
    final seen = lessons.seen.contains(l.id), title = l.title(lessons.language), time = clockText(l.duration(lessons.language));
    return Semantics(
        button: true,
        label: '$title, ${tr(lessonCategories[l.category]!)}, $time${seen ? ', ${tr('Già vista')}' : ''}',
        excludeSemantics: true,
        onTap: () => openPage(context, LessonPage(l)),
        child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => openPage(context, LessonPage(l)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                      aspectRatio: 1,
                      child: Stack(fit: StackFit.expand, children: [
                        LessonCover(l, lessons.language),
                        Positioned(right: 8, bottom: 8, child: _Tag(Text(time, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)))),
                        if (seen) const Positioned(left: 8, top: 8, child: _Tag(Icon(Icons.check, size: 14, color: Color(0xFF34D399)))),
                      ]))),
              const SizedBox(height: 6),
              T(title, raw: true, size: 13, weight: FontWeight.w800),
              T(lessonCategories[l.category]!, size: 11, color: context.c.muted),
            ])));
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), decoration: BoxDecoration(color: const Color(0xCC0E1015), borderRadius: BorderRadius.circular(8)), child: child);
}

/// Copertina disegnata una volta sola e tenuta come immagine: scorrere l'elenco non ridisegna nulla.
class LessonCover extends StatefulWidget {
  const LessonCover(this.lesson, this.lang, {super.key});
  final Lesson lesson;
  final String lang;
  static final _images = <String, ui.Image>{};

  /// Una copertina alla volta: trenta insieme bloccano la scheda grafica dei telefoni modesti.
  static Future<void> _queue = Future.value();
  @override
  State<LessonCover> createState() => _LessonCoverState();
}

class _LessonCoverState extends State<LessonCover> {
  String get _key => '${widget.lesson.id}-${widget.lang}';
  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(LessonCover old) {
    super.didUpdateWidget(old);
    _ask();
  }

  void _ask() {
    if (!LessonCover._images.containsKey(_key)) LessonCover._queue = LessonCover._queue.then((_) => _draw()).catchError((Object _) {});
  }

  Future<void> _draw() async {
    if (!mounted) return;
    final key = _key;
    if (LessonCover._images.containsKey(key)) return;
    const size = 400;
    final rec = ui.PictureRecorder();
    drawCover(Canvas(rec)..scale(size / 1000), widget.lesson, widget.lang);
    final pic = rec.endRecording(), image = await pic.toImage(size, size);
    pic.dispose();
    // ponytail: restano in memoria le copertine delle lingue usate, circa 20 MB l'una
    LessonCover._images[key] = image;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final image = LessonCover._images[_key];
    return image == null ? const ColoredBox(color: Color(0xFF0E1015)) : RawImage(image: image, fit: BoxFit.cover);
  }
}
