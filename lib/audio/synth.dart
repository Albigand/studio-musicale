import 'dart:async';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

import '../core/music.dart';
import '../core/players.dart';
import '../core/util.dart';
import 'dsp.dart';
import 'pulse.dart';

/// Cosa sintetizzare: una nota, un suono tenuto o una percussione.
typedef Job = ({String kind, double freq, double dur});

/// Uscita audio. Quella vera è SoLoud; nei test se ne usa una finta con l'orologio a mano.
abstract class AudioOut {
  Future<void> init();

  /// Secondi sull'orologio del motore: avanza a gradini di un buffer.
  double get rawTime;
  double get latency;
  /// [urgent]: passa davanti alle note preparate in anticipo.
  Future<Object> load(Job job, {bool urgent = false});

  /// Un suono già in coda serve subito.
  void hurry(Job job);
  void unload(Object source);

  /// [at] = istante assoluto; null = subito.
  Object play(Object source, {double? at, double volume = 1, bool loop = false});
  void stop(Object handle, double fade);
  void foreground(bool on);

  /// Suono continuo calcolato al volo (poliritmie). [onBlock] riceve ogni blocco generato; restituisce comandi e arresto.
  Future<PulseVoice> pulse(PulseState state, double at, void Function(PulseBlock) onBlock);

  /// Registrazione lunga, letta dai file dell'app (le lezioni).
  Future<Track> track(String asset);
}

/// Registrazione che si può fermare, spostare e rallentare senza cambiare altezza.
abstract class Track {
  double get position;
  bool get ended;
  void play(double from, double speed);
  void pause();
  void dispose();
}

/// Comandi verso il generatore continuo.
typedef PulseVoice = ({double at, void Function(PulseCommand) send, void Function() stop});

Float32List? _noise;
Uint8List _render(Job j, Map<String, dynamic>? timbre) {
  final noise = _noise ??= makeNoise();
  if (j.kind.startsWith('drum:')) return wav(renderDrum(j.kind.substring(5), noise, j.freq));
  if (j.kind == 'held') return wav(renderHeld(j.freq, withOctaveBelow: j.dur > 0));
  if (j.kind == 'reference') return wav(renderHeld(j.freq, withOctaveBelow: false));
  return wav(renderNote(j.kind, j.freq, j.dur, noise, timbre));
}

/// Isolate che sintetizza i suoni: l'interfaccia non si blocca mai.
class _Worker {
  late final SendPort _to;
  final _queue = <(Job, Completer<Uint8List>)>[];
  Completer<Uint8List>? _current;

  Future<void> start(Map<String, dynamic> timbres) async {
    final from = ReceivePort(), ready = Completer<SendPort>();
    from.listen((m) {
      if (m is SendPort) return ready.complete(m);
      final c = _current!;
      _current = null;
      m is TransferableTypedData ? c.complete(m.materialize().asUint8List()) : c.completeError(StateError('Sintesi: $m'));
      _next();
    });
    await Isolate.spawn(_main, (from.sendPort, timbres));
    _to = await ready.future;
  }

  static void _main((SendPort, Map<String, dynamic>) a) {
    final (back, timbres) = a;
    final inbox = ReceivePort();
    back.send(inbox.sendPort);
    inbox.listen((m) {
      try {
        final job = m as Job;
        back.send(TransferableTypedData.fromList([_render(job, timbres[job.kind])]));
      } catch (e) {
        back.send('$e'); // un suono sbagliato non deve fermare tutti gli altri
      }
    });
  }

  void _next() {
    if (_current != null || _queue.isEmpty) return;
    final (job, c) = _queue.removeAt(0);
    _current = c;
    _to.send(job);
  }

  Future<Uint8List> render(Job j, bool urgent) {
    final c = Completer<Uint8List>();
    urgent ? _queue.insert(0, (j, c)) : _queue.add((j, c));
    _next();
    return c.future;
  }

  void hurry(Job j) {
    final i = _queue.indexWhere((q) => q.$1 == j);
    if (i > 0) _queue.insert(0, _queue.removeAt(i));
  }
}

/// Vero se il telefono non dà un'uscita audio: l'app lo dice e propone di riprovare.
final audioBlocked = ValueNotifier(false);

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
      ..setMaxActiveVoiceCount(512); // contano anche i colpi in attesa: a schermo spento se ne programmano tre secondi
    _so.audioDeviceStartFailures.listen((_) => retry());
    // Tarato sul limitatore di Chromium: scarto entro 0,7 dB, accento e battito nello stesso rapporto del sito.
    final c = _so.filters.compressorFilter..activate();
    c.threshold.value = -8;
    c.ratio.value = 4;
    c.kneeWidth.value = 24;
    c.attackTime.value = 1;
    c.releaseTime.value = 200;
    c.makeupGain.value = 3;
  }

  /// Riprova ad aprire l'uscita audio.
  static Future<void> retry() async {
    try {
      await SoLoud.instance.startAudioDevice();
      audioBlocked.value = false;
    } catch (_) {
      audioBlocked.value = true;
    }
  }

  static Duration _d(double s) => Duration(microseconds: (max(0, s) * 1e6).round());
  @override
  double get rawTime => _so.getEngineTime().inMicroseconds / 1e6;
  @override
  double get latency => (_so.getOutputLatency() + _so.getHardwareOutputLatency()).inMicroseconds / 1e6;
  @override
  Future<Object> load(Job job, {bool urgent = false}) async => _so.loadMem('s${_loaded++}.wav', await _worker.render(job, urgent));
  @override
  void hurry(Job job) => _worker.hurry(job);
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
  Future<Track> track(String asset) async => _SoLoudTrack(_so, await _so.loadAsset(asset));

  @override
  void foreground(bool on) => _so.setAudioDeviceIdleTimeout(on ? null : const Duration(milliseconds: 500));

  @override
  Future<PulseVoice> pulse(PulseState state, double at, void Function(PulseBlock) onBlock) async {
    // ignore: experimental_member_use
    final stream = _so.setRealtimeStream(sampleRate: sampleRate, channels: Channels.mono, bufferFrames: 8192);
    final feeder = await stream.startFloat32Feeder<PulseState>(
        initialState: state,
        onFeed: _feedPulse,
        onMessage: _pulseMessage,
        onUiEvent: (e) => onBlock(e! as PulseBlock),
        chunkFrames: PulseState.block,
        targetBufferedFrames: PulseState.block * 5);
    at = max(at, rawTime + 0.05); // telefono lento: il disegno deve sapere quando si è partiti davvero
    final h = _so.playScheduled(stream.source, _d(at), volume: 0.9 * masterLevel);
    return (
      at: at,
      send: feeder.sendMessage,
      stop: () {
        stop(h as Object, 0.05);
        Timer(const Duration(milliseconds: 400), () async {
          await feeder.dispose();
          await _so.disposeSource(stream.source);
        });
      }
    );
  }
}

int _feedPulse(Float32List out, int frames, PulseState state, void Function(Object?) emit) {
  emit(state.render(out, frames));
  return frames;
}

void _pulseMessage(PulseState state, Object? c) => state.apply(c! as PulseCommand);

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

  /// Rullante e piatti hanno più versioni: due colpi di fila non suonano mai identici.
  final _drums = <String, List<Object>>{};
  int _hit = 0;
  Future<void> init() async {
    await out.init();
    extraDelay = switch (Store.read(_delayKey)) { final num v => v.toDouble().clamp(0, 0.5), _ => 0 };
    for (final d in drums) {
      _drums[d] = [for (var i = 0; i < (d == 'snare' || d == 'hat' ? 3 : 1); i++) await out.load((kind: 'drum:$d', freq: 0.3 + 0.2 * i, dur: 0))];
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
      // una lettura in ritardo conta poco, una puntuale molto: si segue il bordo vero del gradino;
      // dopo una pausa nelle letture si riparte da capo, così i due orologi non si allontanano
      _offset = old == null || (off - old).abs() > 0.15 || wall - _rawAt > 1 ? off : old + (off - old) * (off > old ? 0.3 : 0.02);
      _raw = raw;
      _rawAt = wall;
    } else if (wall - _rawAt > 0.15) {
      _offset = null; // motore fermo: il tempo aspetta e non torna mai indietro
      return _last = max(_last, raw);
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
  final _inUse = <Job>{}; // suoni tenuti: vanno conservati
  Future<Object> _source(Job j, {bool urgent = true}) {
    final hit = _cache.remove(j);
    if (hit != null) {
      if (urgent) out.hurry(j);
      return _cache[j] = hit;
    }
    if (_cache.length >= _maxCached) {
      final old = _cache.keys.firstWhere((k) => !_inUse.contains(k));
      _cache.remove(old)!.then(out.unload, onError: (_) {});
    }
    final f = _cache[j] = out.load(j, urgent: urgent);
    f.then((_) {}, onError: (_) {
      if (_cache[j] == f) _cache.remove(j); // al prossimo tocco si riprova
    });
    return f;
  }

  Job _note(String inst, num midi, double dur) => (kind: inst, freq: freq(midi), dur: inst == 'xylophone' ? 0.85 : dur);

  /// Prepara in anticipo le note che si stanno per toccare.
  void prepare(String inst, Iterable<int> midis, [double dur = 1.6]) {
    for (final m in midis) {
      _source(_note(inst, m, dur), urgent: false).ignore();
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
    final src = await Future.wait([for (final s in sounds) s.midi == null ? Future.value(_drums[s.accent ? 'beepHi' : 'beep']![0]) : _source(_note(inst, s.midi!, s.dur))]);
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
    final h = beat(type, at, volume);
    if (h != null) _track(h, (at ?? now) + 0.4);
  }

  /// Come [drum], ma [flush] non la tocca: la gestisce chi la chiede (il metronomo).
  Object? beat(String type, double? at, double volume) {
    final s = _drums[type] ?? _drums['clave'];
    return s == null ? null : out.play(s[_hit++ % s.length], at: at, volume: volume);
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
  Job? _job;
  int _turn = 0;
  bool get on => midi != null;

  Future<void> start(int m, {double level = 0.16, bool withOctaveBelow = true}) async {
    stop();
    final turn = _turn;
    midi = m;
    _octave = withOctaveBelow;
    _level = level;
    final Job job = (kind: withOctaveBelow ? 'held' : 'reference', freq: synth.freq(m), dur: withOctaveBelow ? 1 : 0);
    final s = await synth._source(job);
    if (turn != _turn) return;
    synth._inUse.add(_job = job);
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
    synth._inUse.remove(_job);
  }
}

late Synth synth;

/// Uscita finta: tempo fermo finché il test non lo sposta, ogni suono finisce in un registro.
class _SoLoudTrack implements Track {
  _SoLoudTrack(this._so, this._source);
  final SoLoud _so;
  final AudioSource _source;
  SoundHandle? _h;
  double _last = 0;

  @override
  bool get ended => _h != null && !_so.getIsValidVoiceHandle(_h!);
  @override
  double get position => _h == null || ended ? _last : _last = _so.getPosition(_h!).inMicroseconds / 1e6;

  @override
  void play(double from, double speed) {
    pause();
    // il guadagno finale del limitatore vale +3 dB: qui si toglie, le voci sono già al volume giusto
    final h = _h = _so.play(_source, volume: 0.71, paused: true);
    _so
      ..setProtectVoice(h, true)
      ..seek(h, SoLoudOut._d(from))
      ..setPreservePitch(h, speed == 1 ? null : PreservePitchMode.speech)
      ..setRelativePlaySpeed(h, speed)
      ..setPause(h, false);
    _last = from;
  }

  @override
  void pause() {
    if (_h == null) return;
    _last = position;
    unawaited(_so.stop(_h!));
    _h = null;
  }

  @override
  void dispose() {
    pause();
    unawaited(_so.disposeSource(_source));
  }
}

@visibleForTesting
class FakeOut implements AudioOut {
  final tracks = <FakeTrack>[];
  @override
  Future<Track> track(String asset) async {
    if (broken) throw StateError('prova');
    tracks.add(FakeTrack(this, asset));
    return tracks.last;
  }

  double time = 0;
  final log = <({String kind, double freq, double dur, double at, double volume, bool loop})>[];
  final stopped = <Object>[];
  bool inForeground = true;
  double Function()? clock;
  @override
  Future<void> init() async {}
  @override
  double get rawTime => clock?.call() ?? time;
  @override
  double get latency => 0;
  @override
  Future<Object> load(Job job, {bool urgent = false}) async => broken ? throw StateError('prova') : job;
  bool broken = false;
  @override
  void hurry(Job job) {}
  @override
  void unload(Object source) {}
  @override
  Object play(Object source, {double? at, double volume = 1, bool loop = false}) {
    final j = source as Job;
    log.add((kind: j.kind, freq: j.freq, dur: j.dur, at: max(at ?? rawTime, rawTime), volume: volume, loop: loop));
    return log.length;
  }

  @override
  void stop(Object handle, double fade) => stopped.add(handle);
  @override
  void foreground(bool on) => inForeground = on;
  @override
  Future<PulseVoice> pulse(PulseState state, double at, void Function(PulseBlock) onBlock) async {
    final buf = Float32List(PulseState.block);
    final t = Timer.periodic(const Duration(milliseconds: 10), (_) {
      while (at + state.frames / sampleRate < rawTime + 0.12) {
        onBlock(state.render(buf, buf.length));
      }
    });
    return (at: at, send: state.apply, stop: t.cancel);
  }
}

class FakeTrack implements Track {
  FakeTrack(this.out, this.asset);
  final FakeOut out;
  final String asset;
  double _from = 0, _t0 = 0, _speed = 0;
  bool disposed = false;
  bool get running => _speed > 0;
  @override
  bool get ended => false;
  @override
  double get position => _from + (out.rawTime - _t0) * _speed;
  @override
  void play(double from, double speed) {
    _from = from;
    _t0 = out.rawTime;
    _speed = speed;
  }

  @override
  void pause() => play(position, 0);
  @override
  void dispose() {
    pause();
    disposed = true;
  }
}
