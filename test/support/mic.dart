import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:studio_musicale/audio/dsp.dart' show sampleRate;
import 'package:studio_musicale/audio/mic.dart';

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
