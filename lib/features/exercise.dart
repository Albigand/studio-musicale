import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/synth.dart';
import '../core/progress.dart';
import '../core/settings.dart';
import '../core/util.dart';

enum Tone { neutral, success, error }

/// Base di tutti gli esercizi: domanda, messaggio, pulsanti, avanzamento automatico.
/// Le schermate la ascoltano; il programma del giorno ne ospita uno alla volta.
abstract class Exercise extends ChangeNotifier {
  /// [level] fissa la difficoltà (programma del giorno); se manca vale quella scelta dall'utente.
  Exercise({this.level, this.onAnswer}) {
    _life = AppLifecycleListener(onPause: pause);
  }
  late final AppLifecycleListener _life;
  final String? level;
  final void Function(bool ok)? onAnswer;

  String get mode;
  String get difficulty => level ?? settings.difficulty;
  Tone tone = Tone.neutral;
  String message = '', playLabel = 'Ascolta', nextLabel = 'Avanti';
  bool busy = false, disposed = false;
  Timer? _advance, _wave;
  final _timers = <Timer>[];

  /// Nuova domanda. [byButton]: l'ha chiesta l'utente.
  void next({bool autoPlay = true, bool byButton = false});
  void play();

  /// Strumento, tonica, ottava o livello sono cambiati.
  void reconfigure() => next();

  /// Notazione o La sono cambiati: la domanda resta.
  void relabel() => refresh();
  /// L'app va in secondo piano o si esce: niente deve partire da solo.
  void pause() {
    cancelAdvance();
    synth.flush();
  }

  void refresh() {
    if (!disposed) notifyListeners();
  }

  void say(Tone t, String m) {
    tone = t;
    message = m;
  }

  void waves(int ms) {
    busy = true;
    _wave?.cancel();
    _wave = Timer(Duration(milliseconds: ms), () {
      busy = false;
      refresh();
    });
  }

  /// Ultima domanda del blocco: la prossima mossa la decide il programma del giorno.
  bool last = false;

  void advanceIn(int ms, [void Function()? then]) {
    _advance?.cancel();
    if (last) return;
    _advance = Timer(Duration(milliseconds: ms), then ?? next);
  }

  void cancelAdvance() => _advance?.cancel();
  void later(int ms, void Function() f) => _timers.add(Timer(Duration(milliseconds: ms), () {
        if (!disposed) f();
      }));

  /// Segna la risposta con le regole del sito: conta la prima, le correzioni valgono 5 punti.
  void answer(Topic topic, bool ok, {required int points, bool firstTry = true}) {
    if (firstTry) progress.log(topic, ok);
    stats.answer(ok, points, firstTry);
    unawaited(ok ? HapticFeedback.lightImpact() : HapticFeedback.mediumImpact());
    if (firstTry) onAnswer?.call(ok);
  }

  @override
  void dispose() {
    disposed = true;
    _advance?.cancel();
    _wave?.cancel();
    for (final t in _timers) {
      t.cancel();
    }
    _life.dispose();
    super.dispose();
  }
}

/// Memoria della nota precedente, facoltativa nelle Note Singole.
class PreviousNote {
  static const _key = 'studioPrev_v1';
  static bool get on => Store.map(_key)['on'] == true;
  static set on(bool v) => Store.write(_key, {'on': v});
}
