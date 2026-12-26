import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/lessons/frame.dart';
import 'package:studio_musicale/lessons/scene.dart';

import 'support/app.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  dynamic read(String f) => jsonDecode(File(f).readAsStringSync());
  final times = read('assets/data/lesson_times.json') as Map, lessons = {for (final j in read('assets/data/lessons.json')) j['id'] as String: Lesson(j, times[j['id']])};

  test('Tempi, note accese e frasi uguali al sito in tutte le lingue', () {
    var n = 0;
    for (final [id, lang, T, i, same, t, e, r, p, any, first, kick, end, notes, parts] in read('test/fixtures/lessons.json')) {
      final s = Scene.at(lessons[id]!, lang, (T as num).toDouble()), why = '$id $lang $T';
      expect((s.i, s.same), (i, same == 1), reason: why);
      void near(double a, num b, String what) => expect(a, closeTo(b, 1e-6), reason: '$why $what');
      for (final (what, a, b) in [('t', s.t, t), ('e', s.e, e), ('r', s.r, r), ('p', s.p, p), ('any', s.any, any), ('first', s.first, first), ('kick', s.kick, kick), ('end', s.end, end)]) {
        near(a, b, what);
      }
      for (final [m, on, since, onPc, sincePc, name] in notes) {
        near(s.on(m), on, 'on');
        near(s.since(m), since, 'since');
        near(s.onPc(m % 12), onPc, 'onPc');
        near(s.sincePc(m % 12), sincePc, 'sincePc');
        expect(s.note(m), name);
      }
      expect(sayParts(s.L(s.lesson.scenes[s.i]['say'])).length, parts, reason: why);
      expect(s.marks.length, parts * 2, reason: why);
      n++;
    }
    expect(n, greaterThan(1000));
  });

  // Fotogrammi del sito: node tool/fixtures_lessons.mjs <cartella>, poi SITO=<cartella> [FOTO=<uscita>]
  final site = Platform.environment['SITO'];
  testWidgets('Ogni scena somiglia al fotogramma del sito', (t) async {
    await t.runAsync(() async {
      await loadFonts();
      final worst = <(double, String)>[], out = Platform.environment['FOTO'];
      for (final [name as String, draw, T] in read('$site/elenco.json')) {
        final rec = ui.PictureRecorder(), c = ui.Canvas(rec)..scale(0.25);
        drawFrame(c, lessons[name.split('-').first]!, 'it', (T as num).toDouble());
        final img = await rec.endRecording().toImage(270, 480), a = (await img.toByteData())!.buffer.asUint8List();
        final codec = await ui.instantiateImageCodec(File('$site/$name.png').readAsBytesSync()), b = (await (await codec.getNextFrame()).image.toByteData())!.buffer.asUint8List();
        var sum = 0;
        for (var i = 0; i < a.length; i++) {
          if (i % 4 != 3) sum += (a[i] - b[i]).abs();
        }
        worst.add((sum / (270 * 480 * 3), '$draw $name'));
        if (out != null) File('$out/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      }
      worst.sort((x, y) => y.$1.compareTo(x.$1));
      // ignore: avoid_print
      print('${worst.length} fotogrammi, media ${(worst.fold(0.0, (s, w) => s + w.$1) / worst.length).toStringAsFixed(2)}; peggiori: ${worst.take(25).map((w) => '${w.$2} ${w.$1.toStringAsFixed(2)}').join(', ')}');
      // in queste due c'è una freccia «→», che nei test non ha un carattere: sul telefono sì
      expect(worst.where((w) => !w.$2.endsWith('octave-5') && !w.$2.endsWith('practice-4')).map((w) => w.$1).reduce(max), lessThanOrEqualTo(6));
    });
  }, skip: site == null);
}
