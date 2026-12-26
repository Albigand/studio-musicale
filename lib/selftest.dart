import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import 'audio/dsp.dart' show MicOptions;
import 'audio/mic.dart';
import 'audio/synth.dart';
import 'core/util.dart';
import 'features/metro.dart';

/// Controllo del nucleo sull'APK definitivo: parte solo compilando con --dart-define=SELFTEST=true e scrive l'esito nel log.
const selfTestOn = bool.fromEnvironment('SELFTEST');

Future<void> selfTest() async {
  void say(String s) => debugPrint('AUTOTEST $s');
  Future<double> peak(Future<void> Function() body) async {
    var top = 0.0;
    final sub = SoLoud.instance.startMixerOutputStream().listen((b) {
      for (final v in Uint8List.fromList(b).buffer.asFloat32List()) {
        top = max(top, v.abs());
      }
    });
    await body();
    SoLoud.instance.stopMixerOutputStream();
    await sub.cancel();
    return top;
  }

  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));
  try {
    final runs = ((Store.read('autotest') as num?) ?? 0).toInt() + 1;
    Store.write('autotest', runs);
    say('avvio numero $runs (dopo il riavvio deve crescere)');
    await wait(1500);
    final note = await peak(() async {
      unawaited(synth.note('piano', 60, 1));
      await wait(1800);
    });
    say('nota: picco ${note.toStringAsFixed(3)}');
    final beat = await peak(() async {
      metro.start();
      await wait(3000);
      metro.stop();
      await wait(300);
    });
    say('metronomo: picco ${beat.toStringAsFixed(3)}');
    var blocks = 0;
    final mic = PitchTracker();
    await mic.start(MicOptions.tuner, (_, _) => blocks++);
    await wait(3000);
    await mic.stop();
    say('microfono: $blocks analisi');
    say(note > 0.05 && beat > 0.05 && blocks > 20 ? 'ESITO VERDE' : 'ESITO ROSSO');
  } catch (e) {
    say('ESITO ROSSO: $e');
  }
}
