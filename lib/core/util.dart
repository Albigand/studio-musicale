import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// Sorgente del caso e dell'ora: nei test si sostituiscono per confrontare l'app con il sito.
double Function() random = Random().nextDouble;
DateTime Function() now = DateTime.now;

int randInt(int n) => (random() * n).floor();
T pickOne<T>(List<T> l) => l[randInt(l.length)];

/// Fisher-Yates nello stesso ordine del sito, così lo stesso seme dà lo stesso risultato.
List<T> shuffled<T>(Iterable<T> list) {
  final a = [...list];
  for (var i = a.length - 1; i > 0; i--) {
    final j = (random() * (i + 1)).floor();
    final t = a[i];
    a[i] = a[j];
    a[j] = t;
  }
  return a;
}

/// Come Math.round: i mezzi vanno verso l'alto anche fra i negativi.
int jsRound(num x) => (x + 0.5).floor();

/// List.sort di Dart non è stabile, quella di JavaScript sì.
List<T> stableSorted<T>(Iterable<T> list, int Function(T, T) cmp) {
  final a = list.indexed.toList()
    ..sort((x, y) {
      final c = cmp(x.$2, y.$2);
      return c != 0 ? c : x.$1 - y.$1;
    });
  return [for (final e in a) e.$2];
}

/// Memoria del dispositivo, con le stesse chiavi del sito.
class Store {
  static SharedPreferences? _p;
  static Future<void> init() async => _p = await SharedPreferences.getInstance();

  static Object? read(String key) {
    try {
      final s = _p?.getString(key);
      return s == null ? null : jsonDecode(s);
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic> map(String key) {
    final v = read(key);
    return v is Map<String, dynamic> ? v : {};
  }

  static void write(String key, Object? v) => _p?.setString(key, jsonEncode(v));
  static Future<void> clear() async => _p?.clear();
}

String dayKey([DateTime? d]) {
  d ??= now();
  return '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';
}

String addDays(String key, int n) {
  final p = key.split('-').map(int.parse).toList();
  return dayKey(DateTime(p[0], p[1], p[2] + n));
}

String capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
