import 'package:flutter/widgets.dart';

import '../audio/synth.dart';
import 'music.dart';
import 'music.dart' as music;
import 'players.dart';
import 'progress.dart';
import 'util.dart';

/// Scelte dell'utente, salvate sul telefono.
class Settings extends ChangeNotifier {
  static const _key = 'studioApp_v1';
  bool light = false, showPrevious = false, dailyVoice = false;
  String? language; // null = lingua del telefono
  String instrument = 'piano', difficulty = 'easy', intervalMode = 'find', lessonLanguage = '';
  int rootPc = 0, octave = 4;
  /// Frequenza del La4: è il sintetizzatore a tenerla.
  double get a4 => synth.a4;
  set a4(double v) => synth.a4 = v;
  Player player = const Player(null);

  void load() {
    final j = Store.map(_key);
    T get<T>(String k, T fallback, bool Function(T) ok) => j[k] is T && ok(j[k] as T) ? j[k] as T : fallback;
    light = get('light', false, (_) => true);
    showPrevious = get('showPrevious', false, (_) => true);
    dailyVoice = get('dailyVoice', false, (_) => true);
    language = get<String>('language', '', I18nCodes.has);
    if (language!.isEmpty) language = null;
    lessonLanguage = get('lessonLanguage', '', I18nCodes.has);
    instrument = get('instrument', 'piano', instruments.containsKey);
    difficulty = get('difficulty', 'easy', levels.containsKey);
    intervalMode = get('intervalMode', 'find', (v) => v == 'find' || v == 'identify');
    rootPc = get('rootPc', 0, (v) => v >= 0 && v < 12);
    octave = get('octave', instruments[instrument]!.defaultOctave, (v) => v >= 1 && v <= 7);
    a4 = get<num>('a4', 440, (v) => v >= 380 && v <= 480).toDouble();
    player = Player.load();
    _notation = get<String>('notation', '', (v) => v == 'it' || v == 'en');
    applyLanguage();
  }

  String get code {
    if (language != null) return language!;
    for (final l in WidgetsBinding.instance.platformDispatcher.locales) {
      if (I18nCodes.has(l.languageCode)) return l.languageCode;
    }
    return 'en';
  }

  void applyLanguage() {
    setLanguage(code);
    music.notation = _notation.isNotEmpty ? _notation : code == 'en' || code == 'de' ? 'en' : 'it';
  }

  /// Cambia qualcosa, salva e avvisa le schermate.
  void update(void Function() change) {
    final before = code;
    change();
    if (before != code) applyLanguage();
    Store.write(_key, {
      'light': light, 'showPrevious': showPrevious, 'dailyVoice': dailyVoice, 'language': language ?? '', 'lessonLanguage': lessonLanguage, 'instrument': instrument,
      'difficulty': difficulty, 'intervalMode': intervalMode, 'rootPc': rootPc, 'octave': octave, 'a4': a4, 'notation': _notation,
    });
    notifyListeners();
  }

  /// Notazione delle note: Do Re Mi oppure C D E. Senza una scelta segue la lingua: inglesi e tedeschi leggono C D E.
  String _notation = '';
  String get notation => music.notation;
  set notation(String v) => music.notation = _notation = v;

  void setInstrument(String id) => update(() {
        instrument = id;
        final m = instruments[id]!;
        octave = difficulty == 'hard' ? [m.oct?.first ?? 2, m.defaultOctave - 1].reduce((a, b) => a > b ? a : b) : m.defaultOctave;
      });

  void setPlayer(String? id) {
    player = Player(id)..save();
    final sound = player.sound;
    if (sound != null && sound != instrument) {
      setInstrument(sound);
    } else {
      notifyListeners();
    }
  }
}

class I18nCodes {
  static bool has(String c) => const ['en', 'it', 'fr', 'de', 'es', 'pt'].contains(c);
}

final settings = Settings();
final stats = Stats();
final progress = Progress();
