import 'dart:math';
import 'dart:typed_data';

import 'dsp.dart' show sampleRate;

/// Un blocco generato: quando comincia (in campioni) e da dove a dove va la velocità. Serve al disegno.
typedef PulseBlock = ({int frame, double dur, double phase, double song, double f0, double f1, bool gliding});

/// Comando per il generatore: 'ratios', 'low', 'glide' [arrivo, secondi], 'div', 'layers', 'a4'.
typedef PulseCommand = (String, List<num>);

/// 0 = colpi separati, 1 = nota.
double blend(double hz) {
  final x = (log(hz / 16) / log(60 / 16)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// Un singolo colpo di cassa, che si trasforma in onda quando accelera.
double hit(double p, double hz, double w, double body) {
  var out = 0.0;
  if (w < 1) {
    final t = p / hz;
    if (t < 0.6) out += (1 - w) * sin(2 * pi * (48 * body * t + 4 * (1 - exp(-t / 0.02)))) * exp(-t / 0.09);
  }
  if (w > 0) out += w * 0.55 * sin(2 * pi * pow(p, 0.6)) * (1 - p);
  return out;
}

/// Voci lente: tamburi di altezza diversa per distinguerle.
const _body = [1.0, 1.7, 2.5, 3.4];

const songBars = <({List<String> name, double root, List<int> chord, List<int> melody})>[
  (name: ['Do', 'C'], root: 65.41, chord: [4, 5, 6], melody: [0, 2, 3, 4, 3, 2, 4, 3]),
  (name: ['La m', 'Am'], root: 55.00, chord: [10, 12, 15], melody: [5, 4, 3, 2, 3, 4, 5, 4]),
  (name: ['Fa', 'F'], root: 43.65, chord: [4, 5, 6], melody: [4, 5, 4, 3, 2, 3, 4, 2]),
  (name: ['Sol', 'G'], root: 49.00, chord: [4, 5, 6], melody: [3, 4, 5, 4, 5, 3, 4, 2]),
];
const songBar = 2.0; // secondi per battuta
const songLayers = ['drums', 'bass', 'chords', 'melody'];

typedef SongVoice = ({String layer, double hz, double t, double gain, double body});

/// Canzone: progressione originale, tutta costruita con lo stesso colpo. [div] rallenta le note fino a farle tornare ritmo.
List<SongVoice> songVoices(double s, double div, List<bool> layers, double a4) {
  double env(double t, double dur, double decay) => min(1, t / 0.004) * min(1, (dur - t) / 0.012) * exp(-t * decay);
  final bar = songBars[s ~/ songBar % songBars.length], inBar = s % songBar, t8 = s % 0.25, i8 = inBar ~/ 0.25;
  final root = bar.root * a4 / 440, idx = bar.melody[i8];
  return [
    if (layers[0]) (layer: 'drums', hz: 2, t: s % 0.5, gain: 0.8, body: 1),
    if (layers[1]) (layer: 'bass', hz: root / div, t: t8, gain: 0.55 * env(t8, 0.25, 5), body: 1),
    if (layers[2])
      for (final (i, r) in bar.chord.indexed) (layer: 'chords', hz: root * 4 * r / bar.chord[0] / div, t: inBar, gain: 0.17 * env(inBar, songBar, 0.5), body: _body[i]),
    if (layers[3]) (layer: 'melody', hz: root * 4 * (idx >= 3 ? 2 : 1) * bar.chord[idx % 3] / bar.chord[0] / div, t: t8, gain: 0.3 * env(t8, 0.25, 4), body: 3),
  ];
}

/// Generatore continuo: due o più ritmi in rapporto fisso, oppure la canzone. Vive in un isolate suo.
class PulseState {
  PulseState({required this.ratios, required this.low, this.song = false, this.div = 1, this.layers = const [true, true, true, true], this.a4 = 440}) : _now = low;
  static const block = 1024;

  List<int> ratios;

  /// Colpi al secondo della voce più lenta.
  double low;
  double _now, _phase = 0, _songTime = 0, div, a4;
  final bool song;
  List<bool> layers;
  ({double from, double to, int start, int length})? _glide;
  int frames = 0;

  void apply(PulseCommand c) {
    final v = c.$2;
    switch (c.$1) {
      case 'ratios':
        ratios = [for (final x in v) x.toInt()];
        _phase = 0;
      case 'low':
        _glide = null;
        low = v[0].toDouble();
      case 'glide':
        _glide = (from: v[0].toDouble(), to: v[1].toDouble(), start: frames, length: (v[2] * sampleRate).round());
      case 'div':
        div = v[0].toDouble();
      case 'layers':
        layers = [for (final x in v) x > 0];
      case 'a4':
        a4 = v[0].toDouble();
    }
  }

  PulseBlock render(Float32List out, int n) {
    final g = _glide;
    if (g != null) {
      final k = min(1.0, (frames - g.start) / g.length);
      low = g.from * pow(g.to / g.from, k);
      if (k >= 1) _glide = null;
    }
    final r = ratios, f0 = _now / r[0], f1 = low / r[0];
    _now = low;
    final rec = (frame: frames, dur: n / sampleRate, phase: _phase, song: _songTime, f0: f0, f1: f1, gliding: g != null);
    if (song) {
      var voices = const <SongVoice>[];
      for (var i = 0; i < n; i++) {
        if (i % 8 == 0) voices = songVoices(_songTime + i / sampleRate, div, layers, a4);
        final dt = (i % 8) / sampleRate;
        var v = 0.0;
        for (final q in voices) {
          final x = (q.t + dt) * q.hz;
          v += q.gain * hit(x - x.floorToDouble(), q.hz, blend(q.hz), q.body);
        }
        out[i] = _filter(v) ;
      }
      _songTime += n / sampleRate;
    } else {
      final step = pow(f1 / f0, 1 / n), w = [for (final x in r) blend(sqrt(f0 * f1) * x)], gain = 0.85 / sqrt(r.length);
      var f = f0;
      for (var i = 0; i < n; i++) {
        var v = 0.0;
        for (var k = 0; k < r.length; k++) {
          final x = _phase * r[k];
          v += hit(x - x.floorToDouble(), f * r[k], w[k], _body[k]) * (1 - 0.35 * w[k]);
        }
        out[i] = _filter(v * gain);
        _phase += f / sampleRate;
        if (_phase >= 1) _phase -= _phase.floorToDouble();
        f *= step;
      }
    }
    frames += n;
    return rec;
  }

  // Passa-alto a 28 Hz (toglie la componente continua) e passa-basso a 4200 Hz, come i filtri del browser
  static List<double> _coefficients(double hz, bool high) {
    final w = 2 * pi * hz / sampleRate, c = cos(w), alpha = sin(w) / 2 * pow(10, -1 / 20), a0 = 1 + alpha; // Q = 1 dB
    final b = high ? (1 + c) / 2 : (1 - c) / 2;
    return [b / a0, (high ? -2 : 2) * b / a0, b / a0, -2 * c / a0, (1 - alpha) / a0];
  }

  final _hp = _coefficients(28, true), _lp = _coefficients(4200, false);
  final _z = Float64List(4);
  double _filter(double x) {
    final h = _hp[0] * x + _z[0];
    _z[0] = _hp[1] * x - _hp[3] * h + _z[1];
    _z[1] = _hp[2] * x - _hp[4] * h;
    final y = _lp[0] * h + _z[2];
    _z[2] = _lp[1] * h - _lp[3] * y + _z[3];
    _z[3] = _lp[2] * h - _lp[4] * y;
    return y;
  }
}
