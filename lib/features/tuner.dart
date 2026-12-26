import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../audio/dsp.dart' show MicOptions;
import '../audio/mic.dart';
import '../audio/synth.dart';
import '../core/i18n.dart';
import '../core/music.dart';
import '../core/util.dart';
import 'voice.dart' show micError, signed;

typedef Tuning = ({String name, List<int> notes, bool pairs});
typedef TunerInstrument = ({String id, String name, Map<int, List<Tuning>> sets});

/// Accordatore: col microfono (scostamento in cent) oppure a orecchio con le note di riferimento.
class Tuner extends ChangeNotifier {
  Tuner() {
    final saved = Store.map(_key);
    _choose('${saved['inst'] ?? 'guitar'}', saved['strings'], saved['preset']);
    status = _idle;
    _life = AppLifecycleListener(onPause: silence);
  }

  /// Uscita o secondo piano: nota e microfono si chiudono subito.
  void silence() {
    stopTone();
    if (mic.running || mic.starting) _stopMic();
  }

  static const _key = 'studioTuner_v1', okCents = 5, maxPoints = 120;
  static const _idle = 'Premi il pulsante e suona, oppure tocca una nota qui sotto e accorda a orecchio.';
  static final List<TunerInstrument> instruments = [
    for (final j in data['tuner'])
      (
        id: j['id'],
        name: j['name'],
        sets: {
          for (final e in ((j['sets'] ?? {}) as Map).entries)
            int.parse(e.key): [for (final t in e.value) (name: t[0] as String, notes: ints(t[1]), pairs: (t as List).length > 2 && t[2] == true)],
        }
      ),
  ];

  late final AppLifecycleListener _life;
  final mic = PitchTracker();
  late final tone = HeldTone(synth);
  late TunerInstrument inst;
  int strings = 0, preset = 0, octave = 4, _silence = 0;
  int? locked, target, ref;
  bool heldSound = true;
  String status = '', hz = '';
  double? cents;
  final _recent = <double>[];
  final history = <double?>[];
  double _pluckEnd = 0;
  Timer? _pluck;

  Tuning? get tuning => inst.sets[strings]?[preset];
  List<int> get notes => tuning?.notes ?? [for (var i = 0; i < 12; i++) (octave + 1) * 12 + i];
  bool get tuned => cents != null && cents!.abs() <= okCents;

  void _choose(String id, Object? n, Object? p) {
    inst = instruments.firstWhere((i) => i.id == id, orElse: () => instruments[1]);
    strings = inst.sets.containsKey(n) ? n! as int : inst.sets.keys.firstOrNull ?? 0;
    final list = inst.sets[strings] ?? const [];
    preset = p is int && p >= 0 && p < list.length ? p : 0;
    locked = null;
  }

  /// Cambia strumento, corde o accordatura; ciò che non esiste torna al primo valore disponibile.
  void pick({String? inst, int? strings, int? preset}) {
    stopTone();
    final id = inst ?? this.inst.id;
    _choose(id, strings ?? (inst == null ? this.strings : Strings.count(id)), preset ?? 0);
    Store.write(_key, {'inst': id, 'strings': this.strings, 'preset': this.preset});
    if (this.strings > 0) Strings.set(id, this.strings);
    _reset();
  }

  void lock(int? midi) {
    locked = midi;
    _reset();
  }

  void _reset() {
    _recent.clear();
    history.clear();
    cents = null;
    target = locked;
    _silence = 0;
    notifyListeners();
  }

  String stringName(int i) {
    final n = notes.length;
    return tuning!.pairs ? '${((n - i) / 2).ceil()}ª coppia' : '${n - i}ª corda';
  }

  int _nearest(double m) {
    if (locked != null) return locked!;
    return tuning == null ? m.round() : tuning!.notes.reduce((a, b) => (b - m).abs() < (a - m).abs() ? b : a);
  }

  void _frame(double f, double dt) {
    final playing = tone.on || synth.now < _pluckEnd; // non accordare sulla nota dell'app
    if (f <= 0 || playing) {
      if (++_silence > 25) {
        _recent.clear();
        cents = null;
      }
      history.add(null);
      if (playing) {
        status = 'Sto suonando la nota di riferimento: fermala per usare il microfono.';
      } else if (_silence > 25) {
        status = 'Suona una corda alla volta.';
      }
    } else {
      _silence = 0;
      final m = 69 + 12 * log(f / synth.a4) / ln2;
      if (_recent.isNotEmpty && (m - _recent.last).abs() > 1) _recent.clear();
      _recent.add(m);
      if (_recent.length > 5) _recent.removeAt(0);
      final med = ([..._recent]..sort())[_recent.length >> 1]; // la mediana scarta i salti isolati
      final to = target = _nearest(med), c = (med - to) * 100, r = c.round(), string = tuning != null;
      cents = c;
      history.add(c);
      hz = '${f.toStringAsFixed(1)} Hz · obiettivo ${synth.freq(to).toStringAsFixed(1)} Hz';
      status = tuned
          ? '✓ Accordata!'
          : r.abs() > 250
              ? 'Sei lontano: devi ${r < 0 ? 'salire' : 'scendere'} di circa ${jsRound(r.abs() / 100)} semitoni'
              : r < 0
                  ? 'Bassa: ${string ? 'tira la corda' : 'alza'} ↑'
                  : 'Alta: ${string ? 'allenta la corda' : 'abbassa'} ↓';
    }
    if (history.length > maxPoints) history.removeAt(0);
    notifyListeners();
  }

  Future<void> toggleMic() async {
    if (mic.running || mic.starting) return _stopMic();
    stopTone();
    denied = false;
    status = 'Richiesta permesso…';
    final started = mic.start(MicOptions.tuner, _frame, onLost: _stopMic);
    notifyListeners();
    try {
      await started;
      if (_gone || !mic.running) return;
      status = 'Suona una corda alla volta.';
    } catch (e) {
      denied = e is MicDenied;
      status = '${tr(micError(e))} ${tr('Intanto puoi accordare a orecchio con le note qui sotto.')}';
    }
    if (!_gone) notifyListeners();
  }

  bool denied = false, _gone = false;
  void _stopMic() {
    unawaited(mic.stop());
    status = 'Microfono spento.';
    _reset();
  }

  // ------------------------------------------------------------- note di riferimento

  static const _sounds = {'bass': 'bass', 'dbass': 'bass', 'ukulele': 'ukulele', 'violin': 'violin', 'viola': 'violin', 'cello': 'cello'};
  void playRef(int midi) {
    final same = ref == midi && tone.on; // la corda pizzicata si può ripizzicare
    stopTone();
    if (same) return;
    ref = midi;
    if (heldSound) {
      unawaited(tone.start(midi, level: 0.3, withOctaveBelow: false));
    } else {
      unawaited(synth.note(_sounds[inst.id] ?? 'guitar', midi, 2.6));
      _pluckEnd = synth.now + 2.7;
      _pluck = Timer(const Duration(milliseconds: 2600), () {
        ref = null;
        notifyListeners();
      });
    }
    notifyListeners();
  }

  void stopTone() {
    _pluck?.cancel();
    tone.stop();
    if (ref != null) {
      synth.flush();
      mic.mute(0.3 + synth.out.latency); // la coda della nota non è la corda di chi accorda
    }
    _pluckEnd = 0;
    ref = null;
    notifyListeners();
  }

  void setHeld(bool v) {
    stopTone();
    heldSound = v;
    notifyListeners();
  }

  void moveOctave(int d) {
    stopTone();
    octave = (octave + d).clamp(1, 6);
    notifyListeners();
  }

  void retune() {
    tone.retune();
    notifyListeners();
  }

  String get centsText => cents == null ? '' : '${signed(cents!.round())} cent';

  @override
  void dispose() {
    _gone = true;
    _life.dispose();
    _pluck?.cancel();
    tone.stop();
    unawaited(mic.stop());
    super.dispose();
  }
}
