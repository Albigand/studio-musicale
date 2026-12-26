import 'dart:async';
import 'dart:developer';

import 'package:flutter/gestures.dart';

import 'synth.dart';

/// Pianifica passi regolari in anticipo sull'orologio audio: un timer guarda avanti, il motore suona all'istante giusto.
class StepClock {
  StepClock({required this.stepDur, required this.onStep, this.onTick, this.onStall, this.ahead = 0.13});
  final double Function() stepDur;

  /// Passo numero k, che deve suonare all'istante t.
  final void Function(int k, double t) onStep;
  final void Function()? onTick;

  /// L'app è rimasta bloccata a lungo: vero = ferma tutto, altrimenti ci si riallinea.
  final bool Function()? onStall;
  double ahead;

  double origin = 0;
  int next = 0;
  Timer? _timer;
  bool get running => _timer != null;
  double timeOf(num k) => origin + k * stepDur();

  void start([double delay = 0.15]) {
    stop();
    origin = synth.now + delay;
    next = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 25), (_) => _tick());
    _tick();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Cambia la durata del passo senza spostare il prossimo colpo.
  void retime(void Function() change) {
    final t = timeOf(next);
    change();
    origin = t - next * stepDur();
  }

  void _tick() {
    final now = synth.now;
    if (timeOf(next) < now - 0.15) {
      if (onStall?.call() ?? false) return;
      origin = now + 0.05 - next * stepDur();
    }
    while (running && timeOf(next) < now + ahead) {
      onStep(next, timeOf(next));
      next++;
    }
    if (running) onTick?.call();
  }

  /// Passo che si sta sentendo adesso, con la parte decimale. Negativo prima dell'inizio.
  double get heardStep => (synth.heard - origin) / stepDur();
}

/// Secondi passati fra il tocco vero e il momento in cui l'app lo elabora.
/// Su Android tocco e [Timeline.now] usano lo stesso orologio monotòno.
double touchAge(PointerEvent e) {
  final d = (Timeline.now - e.timeStamp.inMicroseconds) / 1e6;
  return d > 0 && d < 0.3 ? d : 0;
}
