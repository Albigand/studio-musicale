import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studio_musicale/audio/synth.dart';
import 'package:studio_musicale/core/settings.dart';
import 'package:studio_musicale/main.dart';
import 'package:studio_musicale/ui/exercise_view.dart';
import 'package:studio_musicale/ui/shell.dart';

/// Carattere vero: con quello finto dei test le misure del testo non dicono nulla.
Future<void> loadFonts() async {
  await (FontLoader('Inter')..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
  await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

/// App intera con l'audio finto, su uno schermo della misura voluta.
Future<FakeOut> openApp(WidgetTester t, {Size size = const Size(390, 844), double scale = 1, Map<String, Object> saved = const {}, String language = 'it'}) async {
  t.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearAllTestValues();
  });
  SharedPreferences.setMockInitialValues(saved);
  final t0 = t.binding.clock.now();
  double clock() => t.binding.clock.now().difference(t0).inMicroseconds / 1e6;
  final out = FakeOut()..clock = clock;
  await t.runAsync(() => startUp(out, clock));
  settings.language = language;
  settings.applyLanguage();
  settings.notation = language == 'en' || language == 'de' ? 'en' : 'it';
  shellTab.value = 0;
  await t.pumpWidget(const StudioApp());
  await t.pump();
  return out;
}

/// Lascia passare il tempo a passi, come sul telefono.
Future<void> wait(WidgetTester t, int ms) async {
  for (var i = 0; i < ms; i += 50) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

E exerciseOf<E>(WidgetTester t) => t.widget<ExerciseView>(find.byType(ExerciseView)).exercise as E;

Future<void> open(WidgetTester t, String id) async {
  t.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => sectionOf(id).build()));
  await wait(t, 500);
}

Future<void> close(WidgetTester t) async {
  t.state<NavigatorState>(find.byType(Navigator).first).pop();
  await wait(t, 500);
}
