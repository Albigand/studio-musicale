import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/audio/dsp.dart' show MicOptions, detectPitch, sampleRate;
import 'package:studio_musicale/audio/mic.dart';
import 'package:studio_musicale/audio/pulse.dart';
import 'package:studio_musicale/audio/synth.dart';
import 'package:studio_musicale/core/settings.dart';
import 'package:studio_musicale/features/pulse.dart';
import 'package:studio_musicale/features/voice.dart';
import 'package:studio_musicale/ui/tuner_page.dart';

import 'support/app.dart';

/// Microfono finto: una sinusoide con armoniche alla frequenza voluta, al ritmo dell'orologio del test.
class FakeMic implements MicSource {
  static double hz = 0;
  static bool denied = false;
  static int open = 0;
  Timer? _t;
  double _phase = 0;
  @override
  Future<Stream<Uint8List>> start() async {
    if (denied) throw MicDenied();
    open++;
    final c = StreamController<Uint8List>();
    _t = Timer.periodic(const Duration(milliseconds: 20), (_) {
      final b = ByteData(882 * 2);
      for (var i = 0; i < 882; i++) {
        _phase += 2 * pi * hz / sampleRate;
        b.setInt16(i * 2, hz == 0 ? 0 : ((sin(_phase) + 0.5 * sin(2 * _phase)) * 9000).round(), Endian.little);
      }
      c.add(b.buffer.asUint8List());
    });
    return c.stream;
  }

  @override
  Future<void> stop() async {
    if (_t != null) open--;
    _t?.cancel();
    _t = null;
  }
}

void main() {
  setUpAll(() async {
    await loadFonts();
    newMic = FakeMic.new;
  });
  setUp(() {
    FakeMic.hz = 0;
    FakeMic.denied = false;
    FakeMic.open = 0;
  });

  Future<void> openVoice(WidgetTester t, {Size size = const Size(390, 844), double scale = 1}) async {
    await openApp(t, size: size, scale: scale);
    PitchTracker.clock = () => synth.out.rawTime;
    await open(t, 'vocal');
  }

  testWidgets('Voce: chi canta le note giuste completa i quattro esercizi', (t) async {
    await openVoice(t);
    final e = exerciseOf<VoiceExercise>(t);
    unawaited(e.toggleMic());
    await wait(t, 100);
    expect(e.mic.running, true);
    for (final (sub, area) in [(VoiceSub.single, 'sing'), (VoiceSub.interval, 'singint'), (VoiceSub.phrase, 'singmel'), (VoiceSub.scale, 'scales')]) {
      e.setSub(sub);
      for (var i = 0; i < 2000 && !e.done; i++) {
        FakeMic.hz = synth.freq(e.target);
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(e.done, true, reason: '$sub non completato');
      expect(progress.area(area).ok, 1, reason: '$sub');
    }
    // fuori di mezzo tono non vale
    e.setSub(VoiceSub.single);
    for (var i = 0; i < 300; i++) {
      FakeMic.hz = synth.freq(e.target + 0.6);
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(e.done, false);
    expect(e.detail, contains('Troppo alto'));
    await close(t);
    expect(FakeMic.open, 0, reason: 'uscendo il microfono si chiude');
  });

  testWidgets('Voce: permesso negato, poi concesso; in secondo piano il microfono si chiude', (t) async {
    await openVoice(t);
    final e = exerciseOf<VoiceExercise>(t);
    FakeMic.denied = true;
    await t.tap(find.text('Attiva Microfono'));
    await wait(t, 200);
    expect(find.textContaining('permesso di usare il microfono', findRichText: true), findsOneWidget);
    expect(find.text('Apri le impostazioni del telefono'), findsOneWidget);
    FakeMic.denied = false;
    await t.tap(find.text('Attiva Microfono'));
    await wait(t, 200);
    expect(e.mic.running, true);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await wait(t, 100);
    expect(FakeMic.open, 0);
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await close(t);
  });

  testWidgets('Accordatore: corda giusta, verso giusto, nota di riferimento', (t) async {
    await openApp(t);
    PitchTracker.clock = () => synth.out.rawTime;
    await open(t, 'tuner');
    final tuner = t.state<TunerPageState>(find.byType(TunerPage)).t;
    await t.tap(find.text('Accorda col Microfono'));
    for (final (midi, cents, text) in [(40, 0, 'Accordata'), (45, -20, 'tira la corda'), (64, 30, 'allenta la corda')]) {
      FakeMic.hz = synth.freq(midi + cents / 100);
      await wait(t, 700);
      expect(tuner.target, midi);
      expect(tuner.cents, closeTo(cents, 2), reason: '$midi');
      expect(tuner.status, contains(text));
    }
    tuner.playRef(40);
    await wait(t, 300);
    expect(tuner.status, contains('nota di riferimento'));
    tuner.pick(inst: 'chrom');
    expect(tuner.notes.length, 12);
    FakeMic.hz = synth.freq(70);
    await wait(t, 700);
    expect(tuner.target, 70);
    await close(t);
    expect(FakeMic.open, 0);
  });

  test('Dal ritmo alla nota: a 220 colpi al secondo il battito è un La3, a 3:2 una quinta', () {
    for (final (ratios, low, hz) in [([1], 220.0, 220.0), ([2, 3], 220.0, 110.0)]) {
      final s = PulseState(ratios: ratios, low: low), out = Float32List(4096), b = Float32List(PulseState.block);
      for (var i = 0; i < 24; i++) {
        s.render(b, b.length);
        if (i >= 20) out.setRange((i - 20) * 1024, (i - 19) * 1024, b);
      }
      expect(detectPitch(out, MicOptions.tuner), closeTo(hz, hz * 0.004));
    }
    // piano: due colpi al secondo, ben separati
    final s = PulseState(ratios: [1], low: 2), all = <double>[], b = Float32List(PulseState.block);
    while (all.length < sampleRate * 1.9) {
      s.render(b, b.length);
      all.addAll(b);
    }
    var hits = 0, quiet = 9999;
    for (final v in all) {
      if (v.abs() < 0.03) {
        quiet++;
      } else {
        if (quiet > 2200) hits++;
        quiet = 0;
      }
    }
    expect(hits, 4);
    expect(all.reduce(max), lessThan(1.2));
  });

  testWidgets('Dal ritmo alla nota: accelerazione, sfida e canzone', (t) async {
    await openApp(t);
    await open(t, 'pulse');
    final e = exerciseOf<PulseExercise>(t);
    e.faster();
    await wait(t, 9000);
    expect(e.heard!.low, closeTo(220, 0.5));
    expect(e.readout(e.heard!.low).notes, 'La3');
    expect(e.gliding, false);
    e.setSub(PulseSub.quiz);
    await wait(t, 500);
    expect((e.playing, e.hidden), (true, true));
    e.guess(e.target!);
    await wait(t, 7000);
    expect(stats.score, 15);
    expect(e.heard!.low, closeTo(130.81, 0.5));
    e.setSub(PulseSub.song);
    e.play();
    await wait(t, 3000);
    e.setDiv(40);
    e.toggleLayer(3);
    await wait(t, 500);
    expect(t.takeException(), null);
    await close(t);
  });

  testWidgets('Voce, accordatore e poliritmie entrano a 320 px con testo grande', (t) async {
    await openVoice(t, size: const Size(320, 640), scale: 1.3);
    final v = exerciseOf<VoiceExercise>(t);
    for (final s in VoiceSub.values) {
      v.setSub(s);
      await wait(t, 200);
      expect(t.takeException(), null, reason: '$s');
    }
    await close(t);
    await open(t, 'pulse');
    final p = exerciseOf<PulseExercise>(t);
    for (final s in PulseSub.values) {
      p.setSub(s);
      p.setLow(100);
      await wait(t, 200);
      expect(t.takeException(), null, reason: '$s');
    }
    await close(t);
    await open(t, 'tuner');
    for (final i in ['guitar', 'mandolin', 'chrom']) {
      t.state<TunerPageState>(find.byType(TunerPage)).t.pick(inst: i);
      await wait(t, 200);
      expect(t.takeException(), null, reason: i);
    }
    await close(t);
  });

  testWidgets('Fotografie: voce, accordatore, poliritmie', (t) async {
    final dir = Platform.environment['FOTO'];
    if (dir == null) return;
    await openVoice(t, size: const Size(390, 1300));
    Future<void> shot(String name) => expectLater(find.byType(MaterialApp), matchesGoldenFile('$dir/$name.png'));
    final v = exerciseOf<VoiceExercise>(t);
    unawaited(v.toggleMic());
    for (final s in VoiceSub.values) {
      v.setSub(s);
      for (var i = 0; i < 160; i++) {
        FakeMic.hz = synth.freq(v.target + sin(i / 9) * 0.6);
        await t.pump(const Duration(milliseconds: 20));
      }
      await shot('voice_${s.name}');
    }
    await close(t);
    await open(t, 'tuner');
    final tuner = t.state<TunerPageState>(find.byType(TunerPage)).t;
    unawaited(tuner.toggleMic());
    for (var i = 0; i < 200; i++) {
      FakeMic.hz = synth.freq(45 - (1 - i / 200) * 0.4);
      await t.pump(const Duration(milliseconds: 20));
    }
    await shot('tuner');
    await close(t);
    await open(t, 'pulse');
    final p = exerciseOf<PulseExercise>(t);
    for (final s in PulseSub.values) {
      p.setSub(s);
      if (!p.playing) p.play();
      if (s == PulseSub.chord) p.setLow(130);
      await wait(t, 900);
      await shot('pulse_${s.name}');
    }
    await close(t);
  });
}
