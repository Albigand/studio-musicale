import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../audio/synth.dart';
import '../core/i18n.dart';
import '../core/music.dart';
import '../core/rhythm.dart';
import '../core/util.dart';
import 'rhythm.dart';

enum MetroMode { simple, poly, custom }

/// Ritmo disegnato nel cerchio e usato come metronomo.
typedef CustomRhythm = ({String name, int n, int beat, List<bool> a, List<bool> b, Set<int> pulses, Set<int> strong, String sound, String soundB});
typedef MetroEvent = ({double pos, String sound, double volume});

/// BPM dalla serie di tocchi: mediana degli ultimi intervalli, così un tocco impreciso non rovina tutto.
double? bpmFromTaps(List<double> times) {
  final all = [for (var i = 1; i < times.length; i++) times[i] - times[i - 1]], gaps = all.sublist(max(0, all.length - 7))..sort();
  if (gaps.isEmpty) return null;
  final mid = gaps.length >> 1;
  return 60 / (gaps.length.isOdd ? gaps[mid] : (gaps[mid - 1] + gaps[mid]) / 2);
}

/// Metronomo: semplice, poliritmia fino a tre voci, ritmo disegnato. Continua anche a schermo spento.
class Metro extends ChangeNotifier {
  Metro() {
    _channel.setMethodCallHandler((c) async {
      if (c.method != 'stop') return;
      stop();
      if (c.arguments == 'audio') notice = 'Fermato: una chiamata o un\'altra app sta usando l\'audio.';
      notifyListeners();
    });
  }
  static const _channel = MethodChannel('studio_musicale/app');
  static const minBpm = 20, maxBpm = 300;
  static const kits = {'legno': ['woodhi', 'wood', 'click'], 'bip': ['accent', 'click', 'click'], 'batteria': ['kick', 'snare', 'hat']};
  static const _voices = ['woodhi', 'kick', 'cow'];

  MetroMode mode = MetroMode.simple;
  int bpm = 100, beats = 4, sub = 1, rampStep = 2, rampEvery = 4, rampTo = 140;
  List<int> accents = [2, 1, 1, 1], poly = [3, 2, 0]; // accento: 2 forte, 1 normale, 0 muto
  String notice = ''; // perché si è fermato da solo
  String kit = 'legno', gap = 'off'; // battute mute: 'off', '3+1', '2+2', '4+4', 'random'
  bool ramp = false, pulse = true;
  late CustomRhythm custom = _fromRhythm(rhythmById('son'));

  static CustomRhythm _fromRhythm(RhythmDef r) {
    final m = Meter.of(r);
    return (name: r.name, n: m.steps, beat: m.beat, a: toBits(r.a), b: List.filled(m.steps, false), pulses: m.pulses, strong: {0}, sound: 'clave', soundB: 'snare');
  }

  List<MetroEvent> _events = [];
  int _i = 0, bar = 0;
  double cycle = 0;
  bool mute = false, _wasMute = false;
  Timer? _timer;
  bool get playing => _timer != null;

  /// Colpi già consegnati al motore, con lo stato del metronomo prima di ciascuno: servono per tornare indietro.
  final _sent = <({double t, Object? voice, int i, int bar, double cycle, bool mute, bool wasMute, int bpm})>[];

  double get cycleDur {
    final beat = 60 / bpm;
    return switch (mode) { MetroMode.simple => beats * beat, MetroMode.poly => poly[0] * beat, MetroMode.custom => custom.n / custom.beat * beat };
  }

  List<MetroEvent> buildEvents() {
    final ev = <MetroEvent>[];
    switch (mode) {
      case MetroMode.simple:
        final [hi, lo, soft] = kits[kit]!;
        for (var b = 0; b < beats; b++) {
          final a = accents[b];
          if (a > 0) ev.add((pos: b / beats, sound: a == 2 ? hi : lo, volume: kit == 'bip' ? 2.2 : a == 2 ? 1.2 : 0.9));
          for (var s = 1; s < sub; s++) {
            ev.add((pos: (b + s / sub) / beats, sound: soft, volume: kit == 'batteria' ? 0.7 : 0.9));
          }
        }
      case MetroMode.poly:
        for (final (k, n) in poly.indexed) {
          for (var i = 0; i < n; i++) {
            ev.add((pos: i / n, sound: _voices[k], volume: i == 0 ? 1.1 : 0.85));
          }
        }
      case MetroMode.custom:
        final c = custom;
        for (var i = 0; i < c.n; i++) {
          if (c.a[i]) ev.add((pos: i / c.n, sound: c.sound, volume: 1));
          if (c.b[i]) ev.add((pos: i / c.n, sound: c.soundB, volume: 0.85));
          if (pulse && c.pulses.contains(i)) ev.add((pos: i / c.n, sound: i == 0 ? 'accent' : 'click', volume: i > 0 && c.strong.contains(i) ? 1.7 : 1.3));
        }
    }
    return stableSorted(ev, (a, b) => a.pos.compareTo(b.pos));
  }

  // ------------------------------------------------------------- motore

  bool _background = false;
  double _upTo = 0; // fin dove è già programmato
  static const _near = 0.13, _far = 3.0;

  void _schedule() {
    final now = synth.now, horizon = now + (_background ? _far : _near);
    _upTo = horizon;
    _sent.removeWhere((s) => s.t < now - 0.5);
    if (_events.isEmpty) {
      while (cycle + cycleDur < now) {
        cycle += cycleDur;
      }
      return;
    }
    if (cycle + _events[_i].pos * cycleDur < now - 0.2) cycle = now + 0.05 - _events[_i].pos * cycleDur;
    while (cycle + _events[_i].pos * cycleDur < horizon) {
      final e = _events[_i], t = max(now, cycle + e.pos * cycleDur);
      _sent.add((t: t, voice: mute ? null : synth.beat(e.sound, t, e.volume), i: _i, bar: bar, cycle: cycle, mute: mute, wasMute: _wasMute, bpm: bpm));
      if (++_i >= _events.length) {
        _i = 0;
        cycle += cycleDur;
        _newBar();
      }
    }
  }

  /// Toglie i colpi già programmati oltre un attimo da adesso e riporta il metronomo a quel punto.
  void _rewind([double? from]) {
    final limit = from ?? synth.now + _near, k = _sent.indexWhere((s) => s.t >= limit);
    if (k < 0) return;
    final s = _sent[k];
    for (final x in _sent.skip(k)) {
      if (x.voice != null) synth.out.stop(x.voice!, 0.005);
    }
    _sent.length = k;
    _i = s.i;
    bar = s.bar;
    cycle = s.cycle;
    mute = s.mute;
    _wasMute = s.wasMute;
    bpm = s.bpm;
  }

  /// A ogni battuta si decide se tacere e se accelerare.
  void _newBar() {
    bar++;
    _wasMute = mute;
    if (gap == 'off') {
      mute = false;
    } else if (gap == 'random') {
      mute = !mute && bar > 1 && random() < 0.35; // mai due di fila
    } else {
      final [on, off] = [for (final x in gap.split('+')) int.parse(x)];
      mute = bar % (on + off) >= on;
    }
    if (ramp && bar % rampEvery == 0 && bpm != rampTo) bpm = rampTo > bpm ? min(rampTo, bpm + rampStep) : max(rampTo, bpm - rampStep);
    notifyListeners();
  }

  /// Vero mentre si sente una battuta muta: si programma un attimo prima di sentirla.
  bool get silent => playing && (synth.heard < cycle ? _wasMute : mute);
  String get trainStatus => [
        if (playing && gap != 'off') tr(mute ? 'Ora tace: continua tu!' : 'Ora suona'),
        if (ramp)
          tr(bpm == rampTo
              ? 'Traguardo raggiunto: $rampTo BPM'
              : '${playing ? 'Fra ${rampEvery - bar % rampEvery} battute' : 'Ogni $rampEvery battute'} ${rampTo > bpm ? '+' : '−'}$rampStep BPM, fino a $rampTo'),
      ].join(' · ');

  void toggle() => playing ? stop() : start();
  void start() {
    _halt();
    synth.flush();
    _events = buildEvents();
    cycle = synth.now + 0.1;
    _i = bar = 0;
    mute = _wasMute = false;
    notice = '';
    _timer = Timer.periodic(const Duration(milliseconds: 25), (_) => _schedule());
    _schedule();
    notifyListeners();
    _service('start');
  }

  void _halt() {
    _timer?.cancel();
    _timer = null;
    for (final s in _sent) {
      if (s.voice != null) synth.out.stop(s.voice!, 0.02);
    }
    _sent.clear();
  }

  void stop() {
    if (!playing) return;
    _halt();
    mute = false;
    notifyListeners();
    _service('stop');
    if (_background) synth.out.foreground(false);
  }

  /// Notifica e risveglio del telefono: se il servizio non parte, in primo piano il metronomo suona comunque.
  void _service(String method) => _channel
      .invokeMethod<void>(method, {'title': tr('Metronomo'), 'stop': tr('Ferma')})
      .catchError((Object e) => debugPrint('Servizio del metronomo: $e'), test: (e) => e is PlatformException || e is MissingPluginException);

  /// L'app è andata in secondo piano o è tornata: a schermo spento si programma più avanti.
  void background(bool on) {
    _background = on;
    if (!playing) return;
    if (!on) _rewind();
    _schedule();
    notifyListeners();
  }

  /// Applica una modifica mentre suona, senza perdere il filo: il prossimo colpo resta dov'è.
  void change(void Function() apply) {
    if (!playing) {
      apply();
      return notifyListeners();
    }
    _schedule(); // i colpi fra l'ultimo giro e adesso non si devono perdere
    final now = min(_upTo, synth.now + _near);
    _rewind(now);
    final phase = (now - cycle) / cycleDur % 1;
    apply();
    _events = buildEvents();
    cycle = now - phase * cycleDur;
    _i = _events.indexWhere((e) => e.pos > phase - 1e-9);
    if (_i < 0) {
      _i = 0;
      cycle += cycleDur;
    }
    notifyListeners();
  }

  /// Regola l'allenamento (rampa): i colpi non cambiano.
  void tweak(void Function() apply) {
    apply();
    notifyListeners();
  }

  void setBpm(num v) {
    final to = v.round().clamp(minBpm, maxBpm);
    if (to == bpm) return;
    if (playing && _events.isNotEmpty) {
      _rewind();
      final pos = _events[_i].pos, t = cycle + pos * cycleDur; // il prossimo colpo mantiene il suo istante
      bpm = to;
      cycle = t - pos * cycleDur;
    } else {
      bpm = to;
    }
    notifyListeners();
  }

  final _taps = <double>[];
  String tapInfo = 'L\'app ricava i BPM dai tuoi tocchi.';
  static final _clock = Stopwatch()..start();
  void tap(double age) {
    final t = _clock.elapsedMicroseconds / 1e6 - age;
    if (_taps.isNotEmpty && t - _taps.last > 3.1) _taps.clear();
    _taps.add(t);
    if (_taps.length > 8) _taps.removeAt(0);
    tapInfo = _taps.length < 3 ? 'Continua a battere…' : 'Tempo preso da ${_taps.length} tocchi';
    final v = bpmFromTaps(_taps);
    if (v != null && v.isFinite) setBpm(v);
    notifyListeners();
  }

  void setBeats(int n) => change(() {
        accents = [for (var i = 0; i < n; i++) i == 0 ? 2 : i < accents.length ? accents[i] : 1];
        beats = n;
      });
  void setGap(String g) {
    gap = g;
    if (g == 'off') mute = _wasMute = false;
    notifyListeners();
  }

  void setPoly(List<int> p) => change(() => poly = [...p, 0, 0].take(3).toList());
  void stepPoly(int k, int d) {
    final v = poly[k] + d;
    if (v <= 16 && v >= (k == 2 ? 0 : 1)) change(() => poly = [...poly]..[k] = v);
  }

  void useRhythm(RhythmExercise e) {
    stop();
    custom = (name: '${tr(e.title)} · ${e.meter.sig}', n: e.steps, beat: e.meter.beat, a: [...e.a], b: [...e.b], pulses: {...e.meter.pulses}, strong: e.meter.num > 4 ? {...e.meter.strong} : {0}, sound: e.rhythm.sound ?? 'clave', soundB: e.rhythm.soundB ?? 'snare');
    mode = MetroMode.custom;
    bpm = e.bpm;
    start();
  }

  void usePoly(List<int> r) {
    stop();
    poly = [...r.reversed.take(3), 0, 0].take(3).toList();
    mode = MetroMode.poly;
    start();
  }

  String get tempoName => (data['tempoNames'] as List).firstWhere((t) => bpm < (t[0] as num))[1] as String;
}

final metro = Metro();
