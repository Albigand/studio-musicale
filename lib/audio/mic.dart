import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:record/record.dart';

import 'dsp.dart';

/// Microfono: PCM a 16 bit mono, 44,1 kHz. Quello finto dei test implementa la stessa interfaccia.
abstract class MicSource {
  Future<Stream<Uint8List>> start();
  Future<void> stop();
}

class MicDenied implements Exception {}

class RecordMic implements MicSource {
  AudioRecorder? _rec;
  @override
  Future<Stream<Uint8List>> start() async {
    final rec = _rec = AudioRecorder();
    if (!await rec.hasPermission()) throw MicDenied();
    return rec.startStream(const RecordConfig(
      encoder: AudioEncoder.pcm16bits,
      sampleRate: sampleRate,
      numChannels: 1,
      streamBufferSize: 2048,
      audioInterruption: AudioInterruptionMode.none,
      audioRouteChange: AudioRouteChangeMode.follow, // cuffia staccata: si continua col microfono del telefono
      // niente filtri del telefono: taglierebbero fischi e note tenute
      androidConfig: AndroidRecordConfig(audioSource: AndroidAudioSource.voiceRecognition, manageBluetooth: false),
    ));
  }

  @override
  Future<void> stop() async {
    final rec = _rec;
    _rec = null;
    await rec?.stop();
    await rec?.dispose();
  }
}

MicSource Function() newMic = RecordMic.new;

/// Segue l'altezza di ciò che entra dal microfono.
class PitchTracker {
  MicSource? _mic;
  StreamSubscription<Uint8List>? _sub;
  MicOptions _o = MicOptions.voice;
  Float32List _ring = Float32List(0);
  int _new = 0, _filled = 0, _skipped = 0;
  static final _watch = Stopwatch()..start();

  /// Orologio in secondi; nei test se ne usa uno finto.
  static double Function() clock = () => _watch.elapsedMicroseconds / 1e6;
  double _muteUntil = 0;
  bool get running => _sub != null;
  bool get starting => _starting != 0;
  int _turn = 0, _starting = 0; // ogni avvio ha il suo numero: uno vecchio non può disturbare quello nuovo

  /// Ignora il microfono per [seconds] da adesso: sta suonando l'app. Zero = torna subito ad ascoltare.
  void mute(double seconds) => _muteUntil = clock() + seconds;

  /// [onPitch] riceve la frequenza (-1 = silenzio) e i secondi passati dall'analisi precedente.
  /// [onLost]: il telefono ha chiuso il microfono da solo.
  Future<void> start(MicOptions options, void Function(double hz, double dt) onPitch, {void Function()? onLost}) async {
    if (running || starting) return;
    final turn = _starting = ++_turn;
    _o = options;
    _ring = Float32List(options.size);
    _new = _filled = _skipped = 0;
    final mic = newMic();
    try {
      final stream = await mic.start();
      if (turn != _turn) return await mic.stop(); // l'utente ha cambiato sezione durante la richiesta del permesso
      _mic = mic;
      void lost() {
        if (turn != _turn) return;
        stop().ignore();
        onLost?.call();
      }

      _sub = stream.listen((b) => _feed(b, onPitch), onError: (_) => lost(), onDone: lost);
    } catch (_) {
      mic.stop().ignore();
      if (turn == _turn) rethrow;
    } finally {
      if (_starting == turn) _starting = 0;
    }
  }

  void _feed(Uint8List bytes, void Function(double, double) onPitch) {
    final n = bytes.length ~/ 2, pcm = ByteData.sublistView(bytes), hop = _o.every * sampleRate ~/ 1000, size = _o.size;
    final arrived = clock(), spent = Stopwatch()..start();
    var i = 0;
    while (i < n) {
      final k = min(min(hop - _new, n - i), size);
      _ring.setRange(0, size - k, _ring, k);
      for (var j = 0; j < k; j++) {
        _ring[size - k + j] = pcm.getInt16((i + j) * 2, Endian.little) / 32768;
      }
      i += k;
      _new += k;
      _filled = min(size, _filled + k);
      if (_new < hop || _filled < size) {
        if (_new >= hop) _new = 0;
        continue;
      }
      // telefono lento: si saltano le analisi intermedie, mai l'ultima del blocco
      if (spent.elapsedMilliseconds > 12 && n - i >= hop) {
        _new = 0;
        _skipped++;
        continue;
      }
      _new = 0;
      final captured = arrived - (n - i) / sampleRate;
      onPitch(captured < _muteUntil ? -1 : detectPitch(_ring, _o), hop * (1 + _skipped) / sampleRate);
      _skipped = 0;
      if (_sub == null) return;
    }
  }

  Future<void> stop() async {
    _turn++;
    _starting = 0;
    final sub = _sub, mic = _mic;
    _sub = null;
    _mic = null;
    sub?.cancel().ignore(); // il microfono si chiude senza aspettare nessuno
    await mic?.stop();
  }
}
