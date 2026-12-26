import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../audio/synth.dart';
import '../core/i18n.dart';
import '../core/music.dart' show Json;
import '../core/settings.dart';
import '../core/util.dart';
import '../lessons/scene.dart';

const lessonCategories = {'sound': 'Il suono', 'scales': 'Scale', 'harmony': 'Armonia', 'rhythm': 'Ritmo', 'mind': 'Orecchio e mente', 'practice': 'Pratica'};

/// Le trenta lezioni e ciò che l'utente ha già visto o scelto.
class Lessons extends ChangeNotifier {
  static const _key = 'studioLessons_v1';
  List<Lesson> list = const [];
  Set<String> seen = {};
  bool captions = true;
  double speed = 1;

  /// Lingua dei video: quella dell'app, finché non se ne sceglie un'altra.
  String get language => settings.lessonLanguage.isEmpty ? lang.code : settings.lessonLanguage;
  set language(String v) {
    settings.update(() => settings.lessonLanguage = v == lang.code ? '' : v);
    notifyListeners();
  }

  Future<void> load() async {
    final j = Store.map(_key);
    seen = {for (final MapEntry(:key, :value) in (j['seen'] is Map ? j['seen'] as Map : const {}).entries) if (value == 1 || value == true) '$key'};
    captions = j['cc'] != false;
    speed = speeds.contains(j['speed']) ? (j['speed'] as num).toDouble() : 1;
    if (list.isNotEmpty) return notifyListeners();
    final raw = await Future.wait([rootBundle.loadString('assets/data/lessons.json'), rootBundle.loadString('assets/data/lesson_times.json')]);
    final times = jsonDecode(raw[1]) as Json;
    list = [for (final l in jsonDecode(raw[0]) as List) if (times[l['id']] != null) Lesson(l, times[l['id']])];
    notifyListeners();
  }

  static const speeds = [0.75, 1.0, 1.25, 1.5];
  void update(void Function() change) {
    change();
    Store.write(_key, {'seen': {for (final s in seen) s: 1}, 'cc': captions, 'speed': speed});
    notifyListeners();
  }
}

final lessons = Lessons();

/// Lettore di una lezione: i disegni seguono la posizione dell'audio, non un orologio a parte.
class LessonPlayer extends ChangeNotifier {
  LessonPlayer(this._lesson) {
    _life = AppLifecycleListener(onPause: pause);
    _load();
  }
  late final AppLifecycleListener _life;
  Lesson _lesson;
  Lesson get lesson => _lesson;
  String get lang => lessons.language;
  double get duration => _lesson.duration(lang);

  /// Posizione in secondi: cambia a ogni fotogramma.
  final time = ValueNotifier<double>(0);
  bool playing = false, _disposed = false;

  /// L'audio non si apre: il video va avanti da solo, con i sottotitoli.
  bool silent = false;
  Track? _track;
  int _turn = 0;

  Future<void> _load() async {
    final turn = ++_turn;
    _track?.dispose();
    _track = null;
    silent = false;
    try {
      final t = await synth.out.track('audio/$lang/${_lesson.id}.mp3');
      if (turn != _turn || _disposed) return t.dispose();
      _track = t;
      if (playing) t.play(time.value, lessons.speed);
    } catch (e) {
      debugPrint('audio della lezione: $e');
      if (turn != _turn || _disposed) return;
      silent = true;
    }
    notifyListeners();
  }

  void open(Lesson l) {
    pause();
    _lesson = l;
    time.value = 0;
    unawaited(_load());
    notifyListeners();
    play();
  }

  void setLanguage(String v) {
    if (v == lang) return;
    final was = playing, part = Scene.at(_lesson, lang, time.value).i;
    pause();
    lessons.language = v;
    time.value = _lesson.start(v, part) + 0.02;
    unawaited(_load());
    if (was) play();
    notifyListeners();
  }

  void play() {
    if (time.value >= duration - 0.1) time.value = 0;
    playing = true;
    _track?.play(time.value, lessons.speed);
    notifyListeners();
  }

  void pause() {
    if (!playing) return;
    playing = false;
    _track?.pause();
    if (!_disposed) notifyListeners();
  }

  void toggle() => playing ? pause() : play();

  void seek(double t) {
    time.value = t.clamp(0, duration - 0.05);
    if (playing) _track?.play(time.value, lessons.speed);
  }

  void cycleSpeed() {
    final next = Lessons.speeds[(Lessons.speeds.indexOf(lessons.speed) + 1) % Lessons.speeds.length];
    lessons.update(() => lessons.speed = next);
    if (playing) _track?.play(time.value, next);
    notifyListeners();
  }

  /// A ogni fotogramma. La posizione dell'audio avanza a gradini: si scorre col tempo e la si insegue.
  void tick(double dt) {
    if (!playing) return;
    final track = _track;
    if (track == null && !silent) return; // l'audio si sta caricando
    var t = time.value + dt * lessons.speed;
    if (track != null) {
      if (track.ended) {
        t = duration;
      } else {
        final gap = track.position - t;
        t += gap.abs() > 0.12 ? gap : gap * 0.1;
      }
    }
    if (t > duration * 0.9 && !lessons.seen.contains(_lesson.id)) lessons.update(() => lessons.seen.add(_lesson.id));
    time.value = t.clamp(0, duration - 0.02);
    if (t >= duration - 0.03) pause();
  }

  @override
  void dispose() {
    _disposed = true;
    pause();
    _track?.dispose();
    _life.dispose();
    time.dispose();
    super.dispose();
  }
}
