import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/audio/dsp.dart';
import 'package:studio_musicale/audio/mic.dart';
import 'package:studio_musicale/audio/synth.dart';
import 'package:studio_musicale/core/players.dart';

import 'support/oracle.dart';

class FakeMic implements MicSource {
  FakeMic(this.pcm);
  final Stream<Uint8List> pcm;
  bool stopped = false;
  @override
  Future<Stream<Uint8List>> start() async => pcm;
  @override
  Future<void> stop() async => stopped = true;
}

void main() {
  setUpAll(setUpCore);

  test('C. orologio: gradini, ritardi del sistema e motore fermo', () {
    final out = FakeOut(), rnd = Random(1);
    var wall = 0.0;
    final s = Synth(out, clock: () => wall);
    var last = 0.0, worst = 0.0;
    for (var i = 0; i < 4000; i++) {
      wall += 0.004;
      // il motore avanza di un buffer (11,6 ms), a volte in ritardo di 30 ms
      out.time = ((wall - (rnd.nextDouble() < 0.1 ? 0.03 : 0)) / 0.0116).floor() * 0.0116;
      final t = s.now;
      expect(t, greaterThanOrEqualTo(last));
      last = t;
      if (i > 100) worst = max(worst, (t - wall).abs());
    }
    expect(worst, lessThan(0.015));
    for (var i = 0; i < 500; i++) {
      wall += 0.02;
      final t = s.now;
      expect(t, lessThan(out.time + 0.17)); // fermo: il tempo non scappa in avanti
      expect(t, greaterThanOrEqualTo(last)); // né torna indietro
      last = t;
    }
    final gap = wall - out.time;
    for (var i = 0; i < 50; i++) {
      wall += 0.0116;
      out.time += 0.0116;
      s.now;
    }
    expect(s.now, closeTo(wall - gap, 0.015));
  });

  test('note pianificate con i loro ritardi, flush le ferma', () async {
    final out = FakeOut(), s = Synth(out, clock: () => out.time);
    await s.init();
    out.time = 5;
    await s.play('piano', const [Sound(0, 60, 1), Sound(0.5, 64, 1), Sound.click(1, true)]);
    expect([for (final e in out.log) (e.kind, (e.at - out.log.first.at).toStringAsFixed(2))], [('piano', '0.00'), ('piano', '0.50'), ('drum:beepHi', '1.00')]);
    s.flush();
    expect(out.stopped.length, 3);
    final late = s.play('piano', const [Sound(0, 60, 1)]);
    s.flush(); // fermato prima che il suono sia pronto: non deve partire
    await late;
    expect(out.log.length, 3);
  });

  test('suono tenuto: segue il La e si ferma', () async {
    final out = FakeOut(), s = Synth(out), h = HeldTone(s);
    await h.start(57);
    expect(out.log.single.loop, isTrue);
    expect(out.log.single.freq, closeTo(220, 1e-9));
    s.a4 = 442;
    h.retune();
    await pumpEventQueue();
    expect(out.log.last.freq, closeTo(221, 1e-9));
    h.stop();
    expect(h.on, isFalse);
    expect(out.stopped.length, 2);
  });

  test('microfono: segue la nota, tace quando l\'app suona, si chiude', () async {
    final ctl = StreamController<Uint8List>(sync: true), fake = FakeMic(ctl.stream);
    newMic = () => fake;
    final t = PitchTracker(), got = <double>[];
    var time = 0.0;
    await t.start(MicOptions.voice, (hz, dt) {
      got.add(hz);
      time += dt;
    });
    var phase = 0;
    void feed(double hz, int samples) {
      final b = ByteData(samples * 2);
      for (var i = 0; i < samples; i++) {
        b.setInt16(i * 2, (8000 * sin(2 * pi * hz * phase++ / sampleRate)).round(), Endian.little);
      }
      ctl.add(b.buffer.asUint8List());
    }

    for (var i = 0; i < 40; i++) {
      feed(330, 1024);
    }
    expect(got.last, closeTo(330, 0.5));
    expect(time, closeTo(40 * 1024 / sampleRate, 0.08));
    t.mute(5);
    feed(330, 1024);
    expect(got.last, -1);
    await t.stop();
    expect(fake.stopped, isTrue);
    expect(t.running, isFalse);
  });

  test('microfono: uscire e rientrare durante il permesso, e chiusura dal telefono', () async {
    final first = Completer<Stream<Uint8List>>(), second = Completer<Stream<Uint8List>>(), live = StreamController<Uint8List>();
    final queue = [first, second], mics = <SlowMic>[];
    newMic = () => (mics..add(SlowMic(queue.removeAt(0).future))).last;
    final t = PitchTracker();
    var lost = 0;
    final a = t.start(MicOptions.voice, (_, _) {});
    await t.stop();
    final b = t.start(MicOptions.voice, (_, _) {}, onLost: () => lost++);
    first.complete(const Stream.empty());
    await a;
    expect((mics[0].stopped, t.starting), (true, true), reason: 'il primo avvio si chiude senza toccare il secondo');
    second.complete(live.stream);
    await b;
    expect(t.running, isTrue);
    await live.close();
    await pumpEventQueue();
    expect((t.running, lost, mics[1].stopped), (false, 1, true));
    newMic = () => SlowMic(Future.error(MicDenied()));
    await expectLater(t.start(MicOptions.voice, (_, _) {}), throwsA(isA<MicDenied>()));
    expect((t.running, t.starting), (false, false));
  });

  test('un suono fallito si ritenta al tocco successivo', () async {
    final out = FakeOut()..time = 1, s = Synth(out, clock: () => out.time);
    await s.init();
    out.broken = true;
    await expectLater(s.note('piano', 60), throwsStateError);
    out.broken = false;
    await s.note('piano', 60);
    expect(out.log.single.kind, 'piano');
  });
}

class SlowMic implements MicSource {
  SlowMic(this.pcm);
  final Future<Stream<Uint8List>> pcm;
  bool stopped = false;
  @override
  Future<Stream<Uint8List>> start() => pcm;
  @override
  Future<void> stop() async => stopped = true;
}
