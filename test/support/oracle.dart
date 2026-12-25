import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studio_musicale/core/music.dart';
import 'package:studio_musicale/core/util.dart';

/// Stesso generatore di tool/site.mjs: a parità di seme, stessa sequenza del sito.
void seed(int s) {
  int imul(int a, int b) => (a * b) & 0xFFFFFFFF;
  var a = s;
  random = () {
    a = (a + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = a;
    t = imul(t ^ (t >> 15), t | 1);
    t ^= (t + imul(t ^ (t >> 7), t | 61)) & 0xFFFFFFFF;
    return (t ^ (t >> 14)) / 4294967296;
  };
}

Json fixture(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync()) as Json;

Future<void> setUpCore() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});
  await Store.init();
  await loadData();
}

/// Confronta come JSON e, se diverso, mostra solo il caso che non torna.
void eq(Object? got, Object? want, String what) {
  final a = jsonEncode(got), b = jsonEncode(want);
  if (a != b) fail('$what\n  app:  ${a.length > 600 ? a.substring(0, 600) : a}\n  sito: ${b.length > 600 ? b.substring(0, 600) : b}');
}
