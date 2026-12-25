import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:flutter_test/flutter_test.dart';

void main() => test('la libreria audio si carica sull\'host', () => expect(SoLoud.instance.isInitialized, isFalse));
