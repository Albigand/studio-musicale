import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/audio/dsp.dart';
import 'package:studio_musicale/core/music.dart';
import 'package:studio_musicale/core/util.dart';

import 'support/oracle.dart';

double db(double x) => 20 * log(max(x, 1e-9)) / ln10;
double rms(List<double> s, int from, int to) {
  var e = 0.0;
  for (var i = from; i < to; i++) {
    e += s[i] * s[i];
  }
  return sqrt(e / (to - from));
}

/// Ampiezza di una frequenza in un tratto con finestra di Hann.
double partial(List<double> s, int from, int n, double hz) {
  var re = 0.0, im = 0.0;
  for (var i = 0; i < n; i++) {
    final w = 0.5 - 0.5 * cos(2 * pi * i / n), a = 2 * pi * hz * i / sampleRate;
    re += s[from + i] * w * cos(a);
    im += s[from + i] * w * sin(a);
  }
  return 4 * sqrt(re * re + im * im) / n;
}

void main() {
  late Json fx;
  late Float32List noise;
  setUpAll(() async {
    await setUpCore();
    if (!Directory('test/fixtures/audio').existsSync()) fail('mancano i suoni di riferimento: node tool/fixtures_audio.mjs');
    fx = fixture('audio');
    seed(7);
    noise = makeNoise(random);
  });

  test('A. timbri e percussioni come in Chromium', () {
    final bad = <String>[];
    var worst = 0.0, worstH = 0.0;
    for (final c in fx['sounds']) {
      final want = File('test/fixtures/audio/${c['file']}.f32').readAsBytesSync().buffer.asFloat32List();
      final midi = c['midi'] as int?, freq = midi == null ? 0.0 : 440 * pow(2, (midi - 69) / 12).toDouble();
      final got = midi == null ? renderDrum(c['drum'], noise) : renderNote(c['inst'], freq, (c['dur'] as num).toDouble(), noise, data['timbres'][c['inst']]);
      // livelli a finestre di 10 ms
      const w = 441;
      var level = 0.0;
      for (var i = 0; i + w <= min(got.length, want.length); i += w) {
        final a = db(rms(got, i, i + w)), b = db(rms(want, i, i + w));
        if (b > -50) level = max(level, (a - b).abs());
      }
      worst = max(worst, level);
      if (level > 1) bad.add('${c['file']}: livello ${level.toStringAsFixed(2)} dB');
      if (midi == null) continue;
      // armoniche fino a 8 kHz
      final from = (0.12 * sampleRate).round(), n = (0.2 * sampleRate).round(), top = partial(want, from, n, freq);
      for (var h = 1; h * freq < 8000; h++) {
        final a = partial(got, from, n, h * freq), b = partial(want, from, n, h * freq);
        if (db(b) < db(max(top, 1e-4)) - 45 || db(b) < -65) continue;
        final d = (db(a) - db(b)).abs();
        worstH = max(worstH, d);
        if (d > 1.5) bad.add('${c['file']}: armonica $h ${d.toStringAsFixed(2)} dB');
      }
    }
    // ignore: avoid_print
    print('scarto massimo: livello ${worst.toStringAsFixed(2)} dB, armoniche ${worstH.toStringAsFixed(2)} dB');
    expect(bad, isEmpty, reason: '${bad.length} scarti:\n${bad.take(40).join('\n')}');
  });

  test('D. altezza dal microfono: stesso risultato del sito, entro 2 cent dal vero', () {
    for (final [name, hz, amp, noiseAmp, sd, want] in (fx['pitch'] as List).cast<List>()) {
      final o = name == 'voice' ? MicOptions.voice : MicOptions.tuner;
      seed(sd);
      final b = Float32List(o.size);
      for (var j = 0; j < o.size; j++) {
        final n = random() * 2 - 1;
        b[j] = amp * (sin(2 * pi * hz * j / sampleRate) + 0.5 * sin(4 * pi * hz * j / sampleRate + 1) + 0.25 * sin(6 * pi * hz * j / sampleRate + 2)) + noiseAmp * n;
      }
      final got = detectPitch(b, o);
      double cents(num a, num b) => 1200 * log(a / b) / ln2;
      if (want <= 0 || got <= 0) {
        expect(got, want, reason: '$name $hz Hz, volume $amp, rumore $noiseAmp');
      } else {
        expect(cents(got, want).abs(), lessThan(0.05), reason: '$name $hz Hz contro il sito');
        if (noiseAmp == 0 && hz > o.minHz * 1.02 && hz < o.maxHz * 0.98) expect(cents(got, hz).abs(), lessThan(2), reason: '$name $hz Hz');
      }
    }
  });

  test('suono tenuto: anello senza scatti e alla frequenza giusta', () {
    for (final f in [65.4, 196.0, 440.0, 1046.5]) {
      final s = renderHeld(f), step = (s.first - s.last).abs();
      var biggest = 0.0;
      for (var i = 1; i < s.length; i++) {
        biggest = max(biggest, (s[i] - s[i - 1]).abs());
      }
      expect(step, lessThanOrEqualTo(biggest * 1.01));
      final got = detectPitch(Float32List.fromList(s.sublist(0, 4096)), MicOptions.tuner);
      expect(1200 * log(got / (f / 2)) / ln2, closeTo(0, 3), reason: '$f Hz');
    }
  });
}
