import 'dart:async';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../core/music.dart';
import '../core/players.dart';
import '../core/util.dart';
import 'dsp.dart';

/// Cosa sintetizzare: una nota, un suono tenuto o una percussione.
typedef Job = ({String kind, double freq, double dur});

/// Uscita audio. Quella vera è SoLoud; nei test se ne usa una finta con l'orologio a mano.
abstract class AudioOut {
  Future<void> init();

  /// Secondi sull'orologio del motore: avanza a gradini di un buffer.
  double get rawTime;
  double get latency;
  Future<Object> load(Job job);
  void unload(Object source);

  /// [at] = istante assoluto; null = subito.
  Object play(Object source, {double? at, double volume = 1, bool loop = false});
  void stop(Object handle, double fade);
  void foreground(bool on);
}

Float32List? _noise;
Uint8List _render(Job j, Map<String, dynamic>? timbre) {
  final noise = _noise ??= makeNoise();
  if (j.kind.startsWith('drum:')) return wav(renderDrum(j.kind.substring(5), noise));
  if (j.kind == 'held') return wav(renderHeld(j.freq, withOctaveBelow: j.dur > 0));
  if (j.kind == 'reference') return wav(renderHeld(j.freq, withOctaveBelow: false));
  return wav(renderNote(j.kind, j.freq, j.dur, noise, timbre));
}

/// Isolate che sintetizza i suoni: l'interfaccia non si blocca mai.
class _Worker {
  late final SendPort _to;
  final _waiting = <int, Completer<Uint8List>>{};
  int _n = 0;
  Future<void> start(Map<String, dynamic> timbres) async {
    final from = ReceivePort(), ready = Completer<SendPort>();
    from.listen((m) {
      if (m is SendPort) return ready.complete(m);
      final (id, bytes) = m as (int, TransferableTypedData);
      _waiting.remove(id)!.complete(bytes.materialize().asUint8List());
    });
    await Isolate.spawn(_main, (from.sendPort, timbres));
    _to = await ready.future;
  }

  static void _main((SendPort, Map<String, dynamic>) a) {
    final (back, timbres) = a;
    final inbox = ReceivePort();
    back.send(inbox.sendPort);
    inbox.listen((m) {
      final (id, job) = m as (int, Job);
      back.send((id, TransferableTypedData.fromList([_render(job, timbres[job.kind])])));
    });
  }

  Future<Uint8List> render(Job j) {
    final c = _waiting[++_n] = Completer();
    _to.send((_n, j));
    return c.future;
  }
}

class SoLoudOut implements AudioOut {
  final _so = SoLoud.instance;
  final _worker = _Worker();
  int _loaded = 0;

  @override
  Future<void> init() async {
    await _worker.start(data['timbres']);
    await _so.init(bufferSize: 512, channels: Channels.stereo);
    _so
      ..setAudioDeviceIdleTimeout(null)
      ..setMaxActiveVoiceCount(64);
    // Tarato sul limitatore di Chromium: scarto entro 0,7 dB, accento e battito nello stesso rapporto del sito.
    final c = _so.filters.compressorFilter..activate();
    c.threshold.value = -8;
    c.ratio.value = 4;
    c.kneeWidth.value = 24;
    c.attackTime.value = 1;
    c.releaseTime.value = 200;
    c.makeupGain.value = 3;
  }

  static Duration _d(double s) => Duration(microseconds: (max(0, s) * 1e6).round());
  @override
  double get rawTime => _so.getEngineTime().inMicroseconds / 1e6;
  @override
  double get latency => (_so.getOutputLatency() + _so.getHardwareOutputLatency()).inMicroseconds / 1e6;
  @override
  Future<Object> load(Job job) async => _so.loadMem('s${_loaded++}.wav', await _worker.render(job));
  @override
  void unload(Object source) => unawaited(_so.disposeSource(source as AudioSource));
  @override
  Object play(Object source, {double? at, double volume = 1, bool loop = false}) {
    final s = source as AudioSource;
    if (loop) return _so.play(s, volume: volume, looping: true, fadeIn: const Duration(milliseconds: 120)) as Object;
    return (at == null ? _so.play(s, volume: volume) : _so.playScheduled(s, _d(at), volume: volume)) as Object;
  }

  @override
  void stop(Object handle, double fade) {
    final h = handle as SoundHandle;
    if (!_so.getIsValidVoiceHandle(h)) return;
    _so
      ..fadeVolume(h, 0, _d(fade))
      ..scheduleStop(h, _d(fade));
  }

  @override
  void foreground(bool on) => _so.setAudioDeviceIdleTimeout(on ? null : const Duration(milliseconds: 500));
}

/// Tutto ciò che suona passa da qui.
class Synth {
  Synth(this.out, {double Function()? clock}) : _wall = clock ?? _stopwatch();
  static double Function() _stopwatch() {
    final s = Stopwatch()..start();
    return () => s.elapsedMicroseconds / 1e6;
  }

  final AudioOut out;
  final double Function() _wall;
  double a4 = 440;
  static const drums = ['kick', 'snare', 'hat', 'tap', 'accent', 'click', 'wood', 'woodhi', 'cow', 'clave', 'beep', 'beepHi'];

  final _drums = <String, Object>{};
  Future<void> init() async {
    await out.init();
    extraDelay = switch (Store.read(_delayKey)) { final num v => v.toDouble().clamp(0, 0.5), _ => 0 };
    for (final d in drums) {
      _drums[d] = await out.load((kind: 'drum:$d', freq: 0, dur: 0));
    }
  }

  // ------------------------------------------------------------- orologio

  double? _offset;
  double _raw = -1, _rawAt = 0, _last = 0;

  /// Istante audio, reso continuo: il motore avanza a gradini e a scatti, il tempo dell'app no.
  double get now {
    final raw = out.rawTime, wall = _wall();
    if (raw != _raw) {
      final off = raw - wall, old = _offset;
      // una lettura in ritardo conta poco, una puntuale molto: si segue il bordo vero del gradino
      _offset = old == null || (off - old).abs() > 0.15 ? off : old + (off - old) * (off > old ? 0.3 : 0.02);
      if (old != null && (off - old).abs() > 0.15) _last = 0;
      _raw = raw;
      _rawAt = wall;
    } else if (wall - _rawAt > 0.15) {
      _offset = null; // motore fermo: al prossimo avanzamento si riparte da capo
      return raw;
    }
    return _last = max(_last, wall + (_offset ?? raw - wall));
  }

  static const _delayKey = 'studioDelay_v1';

  /// Ritardo che il telefono non sa misurare (cuffie Bluetooth, schermo): si imposta con la taratura nei Ritmi.
  double extraDelay = 0;
  void setExtraDelay(double s) => Store.write(_delayKey, extraDelay = s.clamp(0, 0.5));

  /// Istante audio che si sta davvero sentendo.
  double get heard => now - out.latency - extraDelay;

  // ------------------------------------------------------------- suoni

  double freq(num midi) => a4 * pow(2, (midi - 69) / 12);

  static const _maxCached = 160;
  final _cache = <Job, Future<Object>>{}; // in ordine d'uso: la prima è la più vecchia
  Future<Object> _source(Job j) {
    final hit = _cache.remove(j);
    if (hit != null) return _cache[j] = hit;
    if (_cache.length >= _maxCached) unawaited(_cache.remove(_cache.keys.first)!.then(out.unload));
    return _cache[j] = out.load(j);
  }

  Job _note(String inst, num midi, double dur) => (kind: inst, freq: freq(midi), dur: inst == 'xylophone' ? 0.85 : dur);

  /// Prepara in anticipo le note che si stanno per toccare.
  void prepare(String inst, Iterable<int> midis, [double dur = 1.6]) {
    for (final m in midis) {
      unawaited(_source(_note(inst, m, dur)));
    }
  }

  final _voices = <(Object, double)>[]; // voce e istante in cui finisce
  int _turn = 0;

  void _track(Object h, double end) {
    final t = now;
    _voices
      ..removeWhere((v) => v.$2 < t)
      ..add((h, end));
  }

  /// Suona note e colpi con i loro ritardi, tutti sullo stesso orologio.
  Future<void> play(String inst, List<Sound> sounds) async {
    final turn = _turn;
    final src = await Future.wait([for (final s in sounds) s.midi == null ? Future.value(_drums[s.accent ? 'beepHi' : 'beep']!) : _source(_note(inst, s.midi!, s.dur))]);
    if (turn != _turn) return; // nel frattempo qualcuno ha fermato tutto
    final alone = sounds.length == 1 && sounds[0].at == 0, t0 = now + 0.03;
    for (final (i, s) in sounds.indexed) {
      _track(out.play(src[i], at: alone ? null : t0 + s.at), t0 + s.at + s.dur * 1.4 + 0.4);
    }
  }

  Future<void> note(String inst, int midi, [double dur = 1.6]) => play(inst, [Sound(0, midi.toDouble(), dur)]);
  Future<void> chord(String inst, List<int> midis, [double stagger = 0.03, double dur = 2.1]) => play(inst, chordSounds(midis, stagger, dur));

  /// Percussione all'istante [at] dell'orologio audio (null = subito).
  void drum(String type, double? at, [double volume = 1]) {
    final s = _drums[type] ?? _drums['clave'];
    if (s != null) _track(out.play(s, at: at, volume: volume), (at ?? now) + 0.4);
  }

  /// Interrompe con dolcezza tutto ciò che suona o è in programma.
  void flush() {
    _turn++;
    for (final (h, _) in _voices) {
      out.stop(h, 0.06);
    }
    _voices.clear();
  }
}

/// Suono tenuto e morbido: bordone della voce e nota di riferimento dell'accordatore.
class HeldTone {
  HeldTone(this.synth);
  final Synth synth;
  Object? _handle;
  int? midi;
  bool _octave = true;
  double _level = 0.16;
  int _turn = 0;
  bool get on => midi != null;

  Future<void> start(int m, {double level = 0.16, bool withOctaveBelow = true}) async {
    stop();
    final turn = _turn;
    midi = m;
    _octave = withOctaveBelow;
    _level = level;
    final s = await synth._source((kind: withOctaveBelow ? 'held' : 'reference', freq: synth.freq(m), dur: withOctaveBelow ? 1 : 0));
    if (turn != _turn) return;
    _handle = synth.out.play(s, loop: true, volume: level / 0.16);
  }

  /// Il La di riferimento è cambiato.
  void retune() {
    if (midi case final m?) unawaited(start(m, level: _level, withOctaveBelow: _octave));
  }

  void stop() {
    _turn++;
    midi = null;
    if (_handle case final h?) synth.out.stop(h, 0.2);
    _handle = null;
  }
}

late Synth synth;

/// Uscita finta: tempo fermo finché il test non lo sposta, ogni suono finisce in un registro.
@visibleForTesting
class FakeOut implements AudioOut {
  double time = 0;
  final log = <({String kind, double freq, double dur, double at, double volume, bool loop})>[];
  final stopped = <Object>[];
  bool inForeground = true;
  @override
  Future<void> init() async {}
  @override
  double get rawTime => time;
  @override
  double get latency => 0;
  @override
  Future<Object> load(Job job) async => job;
  @override
  void unload(Object source) {}
  @override
  Object play(Object source, {double? at, double volume = 1, bool loop = false}) {
    final j = source as Job;
    log.add((kind: j.kind, freq: j.freq, dur: j.dur, at: max(at ?? time, time), volume: volume, loop: loop));
    return log.length;
  }

  @override
  void stop(Object handle, double fade) => stopped.add(handle);
  @override
  void foreground(bool on) => inForeground = on;
}
