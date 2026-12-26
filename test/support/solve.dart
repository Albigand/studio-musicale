import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/audio/synth.dart';
import 'package:studio_musicale/features/exercise.dart';
import 'package:studio_musicale/features/pitch.dart';
import 'package:studio_musicale/features/pulse.dart';
import 'package:studio_musicale/features/rhythm.dart';
import 'package:studio_musicale/features/voice.dart';

import 'mic.dart';

/// Risponde alla domanda che c'è adesso; [ok] = in modo giusto.
Future<void> solve(WidgetTester t, Exercise e, bool ok) async {
  switch (e) {
    case NotesExercise():
      e.press(ok ? e.target! : e.setup.playable.firstWhere((m) => m != e.target));
    case IntervalsExercise():
      final g = e.target!;
      e.find ? e.press(g.root + g.type.semitones + (ok ? 0 : 1)) : e.guess(ok ? g.type : e.setup.intervals.firstWhere((x) => x.id != g.type.id));
    case ChordsExercise():
      e.guess(ok ? e.target!.type : e.setup.chords.firstWhere((x) => x.id != e.target!.type.id));
    case MelodyExercise():
      final all = e.notes.skip(1).toList();
      for (final m in all) {
        e.press(ok ? m : e.setup.playable.firstWhere((x) => x != m));
      }
    case CadenceExercise():
      e.guess(ok ? e.target! : e.options.firstWhere((x) => x.seq != e.target!.seq));
    case MineExercise():
      e.guess(ok ? e.q!.answer : (e.q!.answer + 1) % e.q!.choices.length);
    case PulseExercise():
      e.guess(ok ? e.target! : e.options.firstWhere((x) => x.id != e.target!.id));
    case RhythmExercise(sub: RhythmSub.quiz):
      e.guess(ok ? e.target!.rhythm : e.options.firstWhere((x) => x.id != e.target!.rhythm.id));
    case RhythmExercise(sub: RhythmSub.dictation):
      final goal = e.target!.a;
      for (var i = 0; i < goal.length; i++) {
        if (goal[i] == ok) e.toggleStep(true, i);
      }
      e.verify();
    case RhythmExercise():
      e.play();
      final times = [for (final x in e.expected) x.t + (ok ? 0 : e.clock.stepDur() * 0.9)];
      var i = 0;
      while (e.playing) {
        await t.pump(const Duration(milliseconds: 10));
        while (i < times.length && synth.heard >= times[i]) {
          e.tap(synth.heard - times[i++]);
        }
      }
    case VoiceExercise():
      for (var k = 0; k < 3000 && !e.done; k++) {
        FakeMic.hz = synth.freq(e.target);
        await t.pump(const Duration(milliseconds: 20));
      }
      FakeMic.hz = 0;
    default:
      fail('$e');
  }
}
