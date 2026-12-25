import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:record/record.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('F0: audio e microfono veri', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Text('F0'))));
    final so = SoLoud.instance;
    await so.init(bufferSize: 512);
    var peak = 0.0;
    final sub = so.startMixerOutputStream().listen((b) {
      final s = Int16List.sublistView(Uint8List.fromList(b), 0, b.length & ~1);
      for (final v in s) {
        peak = max(peak, v.abs() / 32768);
      }
    });
    so.play(await so.loadWaveform(WaveForm.sin, false, 1, 0));
    final rec = AudioRecorder();
    final stream = await rec.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 44100, numChannels: 1));
    var chunks = 0;
    final mic = stream.listen((_) => chunks++);
    await Future<void>.delayed(const Duration(seconds: 2));
    debugPrint('NOTTE picco mixer $peak, blocchi microfono $chunks');
    await mic.cancel();
    await rec.stop();
    await sub.cancel();
    expect(chunks, greaterThan(5));
    expect(peak, greaterThan(0.01));
  });
}
