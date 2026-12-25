import 'dart:math';
import 'dart:typed_data';

/// Sintesi e analisi del suono in Dart puro: ripete i nodi Web Audio usati dal sito.
const sampleRate = 44100;
const masterLevel = 0.6;

/// Parametro automatizzato, come AudioParam: gli eventi si ordinano per istante.
class Param {
  Param(this._base);
  final double _base;
  final _t = <double>[], _v = <double>[], _k = <int>[]; // 0 = scatto, 1 = rampa lineare, 2 = esponenziale
  int _i = 0;

  void _add(int kind, double v, double t) {
    var i = _t.length;
    while (i > 0 && _t[i - 1] > t) {
      i--;
    }
    _t.insert(i, t);
    _v.insert(i, v);
    _k.insert(i, kind);
  }

  void set(double v, double t) => _add(0, v, t);
  void lin(double v, double t) => _add(1, v, t);
  void exp(double v, double t) => _add(2, v, t);

  /// Valore all'istante t: va chiamato con istanti crescenti.
  double at(double t) {
    while (_i < _t.length && _t[_i] <= t) {
      _i++;
    }
    final v0 = _i == 0 ? _base : _v[_i - 1];
    if (_i == _t.length || _k[_i] == 0) return v0;
    final t0 = _i == 0 ? 0.0 : _t[_i - 1], x = (t - t0) / (_t[_i] - t0), v1 = _v[_i];
    return _k[_i] == 1 ? v0 + (v1 - v0) * x : v0 * pow(v1 / v0, x);
  }
}

enum Wave { sine, triangle, sawtooth, square }

const _tableSize = 4096;
final _tables = <(Wave, int), Float64List>{};

/// Un periodo dell'onda, con le sole armoniche sotto Nyquist: niente aliasing. Sega e quadra sono normalizzate come in Chromium.
Float64List _table(Wave w, double freq) {
  var n = max(1, sampleRate / 2 ~/ freq.abs().clamp(1, 1e9));
  if (n > 64) n = n ~/ 16 * 16; // poche tabelle anche per i suoni gravi
  if (n > 1024) n = 1024;
  return _tables.putIfAbsent((w, w == Wave.sine ? 1 : n), () {
    final t = Float64List(_tableSize + 1);
    for (var h = 1; h <= (w == Wave.sine ? 1 : n); h++) {
      final a = switch (w) {
        Wave.sine => 1.0,
        Wave.triangle => h.isOdd ? 8 / (pi * pi * h * h) * (h % 4 == 1 ? 1 : -1) : 0.0,
        Wave.sawtooth => 0.848 * 2 / (pi * h) * (h.isOdd ? 1 : -1),
        Wave.square => h.isOdd ? 0.848 * 4 / (pi * h) : 0.0,
      };
      if (a == 0) continue;
      for (var i = 0; i <= _tableSize; i++) {
        t[i] += a * sin(2 * pi * (h * i % _tableSize) / _tableSize);
      }
    }
    return t;
  });
}

/// Tela su cui si sommano i suoni di una voce.
class Voice {
  Voice(double seconds) : buf = Float64List((seconds * sampleRate).ceil());
  final Float64List buf;

  void osc(Wave wave, double freq, {double cents = 0, double gain = 1, Param? gainAt, Param? freqAt, double Function(double t)? bend, double stop = double.infinity}) {
    final k = pow(2, cents / 1200) as double, table = _table(wave, freq * k);
    final end = min(buf.length, stop.isFinite ? (stop * sampleRate).ceil() : buf.length);
    var phase = 0.0;
    for (var i = 0; i < end; i++) {
      final t = i / sampleRate, x = phase * _tableSize, j = x.floor();
      buf[i] += (table[j] + (table[j + 1] - table[j]) * (x - j)) * gain * (gainAt?.at(t) ?? 1);
      var f = freqAt?.at(t) ?? freq;
      if (bend != null) f += bend(t);
      phase += f * k / sampleRate;
      phase -= phase.floorToDouble();
    }
  }

  void noise(Float32List source, {double offset = 0, double stop = double.infinity}) {
    final o = (offset * sampleRate).round(), end = min(min(buf.length, source.length - o), stop.isFinite ? (stop * sampleRate).ceil() : buf.length);
    for (var i = 0; i < end; i++) {
      buf[i] += source[i + o];
    }
  }

  void gain(Param p, [double Function(double t)? plus]) {
    for (var i = 0; i < buf.length; i++) {
      final t = i / sampleRate;
      buf[i] *= p.at(t) + (plus?.call(t) ?? 0);
    }
  }

  void mix(Voice v, [double g = 1]) {
    for (var i = 0; i < min(buf.length, v.buf.length); i++) {
      buf[i] += v.buf[i] * g;
    }
  }

  /// Biquad con le formule di Web Audio: Q in dB per passa-basso e passa-alto, lineare per il passa-banda.
  void filter(String type, Param freq, double q) {
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0, b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0, last = -1.0;
    for (var i = 0; i < buf.length; i++) {
      if (i % 8 == 0) {
        final f = min(freq.at(i / sampleRate), sampleRate / 2 - 1);
        if (f != last) {
          last = f;
          final w = 2 * pi * f / sampleRate, c = cos(w), s = sin(w);
          final alpha = type == 'bandpass' ? s / (2 * q) : s / (2 * pow(10, q / 20)), a0 = 1 + alpha;
          switch (type) {
            case 'lowpass':
              b0 = b2 = (1 - c) / 2 / a0;
              b1 = (1 - c) / a0;
            case 'highpass':
              b0 = b2 = (1 + c) / 2 / a0;
              b1 = -(1 + c) / a0;
            default:
              b0 = alpha / a0;
              b1 = 0;
              b2 = -b0;
          }
          a1 = -2 * c / a0;
          a2 = (1 - alpha) / a0;
        }
      }
      final x = buf[i], y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
      x2 = x1;
      x1 = x;
      y2 = y1;
      y1 = y;
      buf[i] = y;
    }
  }
}

Float32List makeNoise([double Function()? rnd]) {
  final r = rnd ?? Random(7).nextDouble;
  return Float32List.fromList([for (var i = 0; i < sampleRate * 2; i++) r() * 2 - 1]);
}

Param _env(List<(int, double, double)> points) {
  final p = Param(1);
  for (final (k, v, t) in points) {
    k == 0 ? p.set(v, t) : k == 1 ? p.lin(v, t) : p.exp(v, t);
  }
  return p;
}

/// Una nota intera, già al volume finale (prima del compressore). [timbre] = riga di TIMBRES, per gli strumenti che ce l'hanno.
Float64List renderNote(String inst, double freq, double dur, Float32List noise, [Map<String, dynamic>? timbre]) {
  const tail = 0.05;
  switch (inst) {
    case 'piano':
      final v = Voice(dur + tail);
      for (final (ratio, wave, g, cents) in const [(1, Wave.triangle, 0.72, 0.0), (1, Wave.sine, 0.35, 3.5), (2, Wave.sine, 0.28, -2.0), (3, Wave.sine, 0.11, 1.5), (4, Wave.sine, 0.05, 0.0)]) {
        v.osc(wave, freq * ratio, cents: cents, gainAt: _env([(0, g, 0), if (ratio > 1) (2, 0.001, dur * (0.7 / ratio))]));
      }
      v.gain(_env([(0, 0.0001, 0), (1, 0.62, 0.012), (2, 0.22, 0.292), (2, 0.0001, dur)]));
      v.filter('lowpass', _env([(0, min(freq * 7, 6500), 0), (2, max(freq * 1.4, 240), dur)]), 1.1);
      return _out(v);
    case 'guitar':
      final v = Voice(dur + tail)
        ..osc(Wave.sawtooth, freq, gain: 0.42)
        ..osc(Wave.triangle, freq, gain: 0.58, cents: 2.5)
        ..gain(_env([(0, 0.0001, 0), (1, 0.68, 0.008), (2, 0.18, 0.22), (2, 0.0001, dur)]))
        ..filter('lowpass', _env([(0, min(freq * 9, 7200), 0), (2, max(freq * 1.15, 180), dur * 0.85)]), 1.6);
      return _out(v);
    case 'violin':
      final v = Voice(dur + tail), depth = _bend(5.4, freq * 0.011, 0.35);
      for (final (c, g) in const [(0.0, 0.5), (-4.0, 0.25), (4.0, 0.25)]) {
        v.osc(Wave.sawtooth, freq, cents: c, gain: g, bend: depth);
      }
      v
        ..gain(_env([(0, 0.0001, 0), (1, 0.46, 0.16), (1, 0.42, dur - 0.35), (2, 0.0001, dur)]))
        ..filter('bandpass', Param(min(freq * 2.4, 3200)), 0.85);
      return _out(v);
    case 'flute':
      final v = Voice(dur + tail), breath = Voice(dur + tail)
        ..noise(noise)
        ..filter('bandpass', Param(freq * 2.2), 3.5)
        ..gain(_env([(0, 0.09, 0), (2, 0.02, 0.25)]));
      v
        ..osc(Wave.sine, freq)
        ..osc(Wave.sine, freq * 2, gain: 0.14)
        ..mix(breath)
        ..gain(_env([(0, 0.0001, 0), (1, 0.55, 0.09), (1, 0.48, dur - 0.28), (2, 0.0001, dur)]));
      return _out(v);
    case 'xylophone':
      return _out(Voice(0.9)
        ..osc(Wave.sine, freq, gainAt: _env([(0, 0.0001, 0), (1, 0.75, 0.004), (2, 0.0001, 0.85)]))
        ..osc(Wave.sine, freq * 4, gainAt: _env([(0, 0.0001, 0), (1, 0.28, 0.002), (2, 0.0001, 0.14)]), stop: 0.2));
  }
  final s = timbre!, end = dur * s['dur'], gain = (s['gain'] as num).toDouble();
  final [attack, sustain, decay, release] = [for (final x in s['env']) (x as num).toDouble()];
  final vib = s['vib'] as List?, trem = s['trem'] as List?, v = Voice(end + tail);
  final bend = vib == null ? null : _bend((vib[0] as num).toDouble(), freq * vib[1], (vib[2] as num).toDouble());
  for (final o in s['osc']) {
    v.osc(Wave.values.byName(o[0]), freq * o[1], gain: (o[2] as num).toDouble(), cents: (o[3] as num).toDouble(), bend: bend);
  }
  final f = s['filter'] as List?;
  if (f != null) {
    double hz(num k) => min(9000, max(freq * k, ((s['floor'] ?? 0) as num).toDouble()));
    v.filter(f[0], _env([(0, hz(f[1]), 0), (2, hz(f[2]), release > 0 ? 0.12 : end)]), (f[3] as num).toDouble());
  }
  if (s['breath'] != null) {
    v.mix(Voice(end + tail)..noise(noise)..filter('bandpass', Param(freq * 3), 1.5), (s['breath'] as num).toDouble());
  }
  v.gain(
      _env([(0, 0.0001, 0), (1, gain, attack), (1, gain * sustain, attack + decay), if (release > 0) (0, gain * sustain, max(attack + decay, end - release)), (2, 0.0001, end)]),
      trem == null ? null : (t) => gain * trem[1] * sin(2 * pi * trem[0] * t));
  return _out(v);
}

double Function(double) _bend(double hz, double depth, double rise) {
  return (t) => sin(2 * pi * hz * t) * depth * min(1, t / rise);
}

Float64List _out(Voice v) {
  for (var i = 0; i < v.buf.length; i++) {
    v.buf[i] *= masterLevel;
  }
  return v.buf;
}

/// Percussioni e colpi secchi. 'beep' e 'beepHi' sono i colpi degli esercizi sul tempo.
Float64List renderDrum(String type, Float32List noise, [double offset = 0.3]) {
  final v = Voice(0.36);
  void tone(Wave w, double f0, double f1, double sweep, double dur, double level) => v.osc(w, f0,
      freqAt: f0 == f1 ? null : _env([(0, f0, 0), (2, f1, sweep)]), gainAt: _env([(0, level, 0), (2, 0.0001, dur)]), stop: dur + 0.02);
  void hiss(double freq, double dur, double level) => v.mix(Voice(dur + 0.02)
    ..noise(noise, offset: offset)
    ..filter('highpass', Param(freq), 1)
    ..gain(_env([(0, level, 0), (2, 0.0001, dur)])));
  switch (type) {
    case 'kick':
      tone(Wave.sine, 160, 48, 0.07, 0.3, 1.1);
    case 'snare':
      tone(Wave.triangle, 210, 150, 0.05, 0.12, 0.45);
      hiss(1600, 0.16, 0.5);
    case 'hat':
      hiss(7500, 0.05, 0.35);
    case 'tap':
      tone(Wave.triangle, 520, 380, 0.03, 0.07, 0.5);
    case 'accent':
      tone(Wave.sine, 1500, 1500, 0, 0.05, 0.3);
    case 'click':
      tone(Wave.sine, 1000, 1000, 0, 0.04, 0.18);
    case 'wood':
      tone(Wave.sine, 900, 860, 0.02, 0.07, 0.8);
    case 'woodhi':
      tone(Wave.sine, 1320, 1260, 0.02, 0.08, 0.9);
    case 'cow':
      tone(Wave.square, 587, 587, 0, 0.12, 0.16);
      tone(Wave.square, 845, 845, 0, 0.12, 0.16);
    case 'beep':
      tone(Wave.sine, 1000, 1000, 0, 0.06, 0.4);
    case 'beepHi':
      tone(Wave.sine, 1600, 1600, 0, 0.06, 0.7);
    default:
      tone(Wave.sine, 2350, 2300, 0.02, 0.09, 0.75);
  }
  return _out(v);
}

/// Suono tenuto (bordone, nota di riferimento): un anello di periodi interi, si ripete senza scatti.
Float64List renderHeld(double freq, {bool withOctaveBelow = true, double level = 0.16}) {
  final low = withOctaveBelow ? freq / 2 : freq, periods = max(1, (low * 2).round()), n = (periods * sampleRate / low).round();
  final f = periods * sampleRate / n * (withOctaveBelow ? 2 : 1); // corretta di meno di un centesimo di cent
  final v = Voice(2 * n / sampleRate + 0.001)..osc(Wave.sawtooth, f, gain: withOctaveBelow ? 0.7 : 1);
  if (withOctaveBelow) v.osc(Wave.sawtooth, f / 2, gain: 0.5);
  v.filter('lowpass', Param(max(900, min(4000, freq * 5))), 1);
  return Float64List.fromList([for (var i = n; i < 2 * n; i++) v.buf[i] * level * masterLevel]);
}

/// WAV a 16 bit mono.
Uint8List wav(Float64List s) {
  final b = ByteData(44 + s.length * 2);
  void text(int o, String t) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(o + i, t.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  b.setUint32(4, 36 + s.length * 2, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, sampleRate, Endian.little);
  b.setUint32(28, sampleRate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  text(36, 'data');
  b.setUint32(40, s.length * 2, Endian.little);
  for (var i = 0; i < s.length; i++) {
    b.setInt16(44 + i * 2, (s[i] * 32767).round().clamp(-32768, 32767), Endian.little);
  }
  return b.buffer.asUint8List();
}

// ---------------------------------------------------------------- altezza dal microfono

class MicOptions {
  const MicOptions({required this.size, required this.minHz, required this.maxHz, required this.minLevel, required this.every});
  final int size, every;
  final double minHz, maxHz, minLevel;
  static const voice = MicOptions(size: 2048, minHz: 65, maxHz: 3200, minLevel: 0.005, every: 15);
  static const tuner = MicOptions(size: 4096, minHz: 28, maxHz: 2200, minLevel: 0.0015, every: 48);
}

/// Altezza in Hz con l'autocorrelazione normalizzata (metodo McLeod). -1 = silenzio o rumore.
double detectPitch(Float32List input, MicOptions o, [int rate = sampleRate]) {
  final n = input.length, buf = Float32List(n);
  var mean = 0.0, rms = 0.0;
  for (final v in input) {
    mean += v;
  }
  mean /= n;
  for (var i = 0; i < n; i++) {
    buf[i] = input[i] - mean;
    rms += buf[i] * buf[i];
  }
  if (sqrt(rms / n) < o.minLevel) return -1;
  final maxLag = min(n >> 1, (rate / o.minHz).ceil() + 2), win = n - maxLag, c = Float32List(maxLag + 1);
  var e0 = 0.0;
  for (var j = 0; j < win; j++) {
    e0 += buf[j] * buf[j];
  }
  var e1 = e0;
  for (var lag = 0; lag <= maxLag; lag++) {
    var sum = 0.0;
    for (var j = 0; j < win; j++) {
      sum += buf[j] * buf[j + lag];
    }
    c[lag] = 2 * sum / (e0 + e1 == 0 ? 1 : e0 + e1);
    if (lag + win < n) e1 += buf[lag + win] * buf[lag + win] - buf[lag] * buf[lag];
  }
  final peaks = <int>[];
  var lag = 1, best = 0.0;
  while (lag < maxLag && c[lag] > 0) {
    lag++;
  }
  while (lag < maxLag) {
    while (lag < maxLag && c[lag] <= 0) {
      lag++;
    }
    var p = -1;
    while (lag < maxLag && c[lag] > 0) {
      if (c[lag] >= c[lag - 1] && c[lag] > c[lag + 1] && (p < 0 || c[lag] > c[p])) p = lag;
      lag++;
    }
    if (p > 0) {
      peaks.add(p);
      best = max(best, c[p]);
    }
  }
  if (best < 0.6) return -1;
  double refine(int p) {
    final a = (c[p - 1] + c[p + 1]) / 2 - c[p], b = (c[p + 1] - c[p - 1]) / 2;
    return a != 0 ? p - b / (2 * a) : p.toDouble();
  }

  var period = refine(peaks.firstWhere((p) => c[p] >= best * 0.88));
  for (var k = 2; period * k < min(maxLag - 3, 420); k *= 2) {
    var p = (period * k + 0.5).floor();
    while (p + 1 < maxLag && c[p + 1] > c[p]) {
      p++;
    }
    while (p > 1 && c[p - 1] > c[p]) {
      p--;
    }
    if (c[p] < best * 0.8 || (p - period * k).abs() > period * 0.2) break;
    period = refine(p) / k;
  }
  final f = rate / period;
  return f < o.minHz || f > o.maxHz ? -1 : f;
}
