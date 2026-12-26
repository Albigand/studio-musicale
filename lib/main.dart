import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'audio/synth.dart';
import 'core/i18n.dart';
import 'core/info.dart';
import 'core/music.dart';
import 'core/rhythm.dart';
import 'core/settings.dart';
import 'core/util.dart';
import 'features/daily.dart';
import 'features/lesson.dart';
import 'features/metro.dart';
import 'selftest.dart';
import 'ui/shell.dart';
import 'theme/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerLicenses();
  // come Android 15 fa comunque: stessa disposizione su ogni versione, anche dopo lo schermo intero
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  runApp(const Boot());
}

/// Dati, preferenze e audio, nell'ordine in cui servono.
Future<void> startUp([AudioOut? out, double Function()? clock]) async {
  await Store.init();
  await loadData();
  synth = Synth(out ?? SoLoudOut(), clock: clock);
  await _loadSaved();
  await synth.init();
  if (selfTestOn) unawaited(selfTest());
}

Future<void> _loadSaved() async {
  settings.load();
  stats.load();
  progress.load();
  RhythmStore.load();
  await lessons.load();
}

/// Cancella tutto ciò che l'app ricorda, tranne la lingua: cambiarla sotto gli occhi confonderebbe.
Future<void> clearAllData() async {
  final code = settings.language;
  metro.stop();
  await Store.clear();
  await _loadSaved();
  DailyPlan.forget();
  synth.extraDelay = 0;
  settings.update(() => settings.language = code);
}

/// Avvio: se qualcosa va storto lo dice e permette di riprovare, invece di restare su uno schermo vuoto.
class Boot extends StatefulWidget {
  const Boot({super.key, this.start = startUp});
  final Future<void> Function() start;
  @override
  State<Boot> createState() => _BootState();
}

class _BootState extends State<Boot> {
  late Future<void> _ready = widget.start();
  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: _ready,
      builder: (context, s) => s.connectionState == ConnectionState.done && !s.hasError
          ? const StudioApp()
          : MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: appTheme(false),
              home: Scaffold(
                  body: Center(
                      child: !s.hasError
                          ? const CircularProgressIndicator()
                          : Padding(
                              padding: const EdgeInsets.all(Gap.xl),
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.volume_off, size: IconSize.hero, color: amber),
                                const SizedBox(height: Gap.l),
                                // i dizionari potrebbero non essere stati caricati: due lingue bastano
                                const Text('L\'app non riesce ad avviarsi.\nThe app could not start.', textAlign: TextAlign.center, style: TextStyle(fontSize: Txt.title, fontWeight: Weight.strong)),
                                const SizedBox(height: Gap.s),
                                Text('${s.error}', textAlign: TextAlign.center, style: const TextStyle(fontSize: Txt.caption)),
                                const SizedBox(height: Gap.l),
                                FilledButton(onPressed: () => setState(() => _ready = widget.start()), child: const Text('Riprova · Retry')),
                              ]))))));
}

class StudioApp extends StatefulWidget {
  const StudioApp({super.key});
  @override
  State<StudioApp> createState() => _StudioAppState();
}

class _StudioAppState extends State<StudioApp> {
  // creati una volta sola: un tema nuovo a ogni impostazione farebbe ridisegnare tutta l'app per 200 ms
  static final _dark = appTheme(false), _light = appTheme(true);
  String _shown = '${lang.code}$notation';
  @override
  void initState() {
    super.initState();
    settings.addListener(_changed);
  }

  @override
  void dispose() {
    settings.removeListener(_changed);
    super.dispose();
  }

  /// Lingua e notazione sono globali: quando cambiano si ridisegna tutto, senza perdere la schermata aperta.
  void _changed() {
    final now = '${lang.code}$notation';
    if (now != _shown) {
      _shown = now;
      void rebuild(Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
      title: 'Studio Musicale',
      debugShowCheckedModeBanner: false,
      theme: settings.light ? _light : _dark,
      locale: Locale(lang.code),
      supportedLocales: [for (final l in I18n.languages.keys) Locale(l)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: (settings.light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light)
              .copyWith(systemNavigationBarColor: Colors.transparent, systemNavigationBarIconBrightness: settings.light ? Brightness.dark : Brightness.light),
          child: AudioBanner(child: child!)),
      home: const Shell());
}

/// Avviso in alto quando il telefono non dà un'uscita audio.
class AudioBanner extends StatelessWidget {
  const AudioBanner({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: audioBlocked,
      child: child,
      builder: (context, blocked, child) => Column(children: [
            if (blocked)
              Material(
                  color: amber,
                  child: SafeArea(
                      bottom: false,
                      child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Gap.l),
                          child: Row(children: [
                            Expanded(child: Text(tr('L\'audio del telefono non risponde.'), style: const TextStyle(color: ink, fontWeight: Weight.strong))),
                            TextButton(onPressed: SoLoudOut.retry, child: Text(tr('Riattiva audio'), style: const TextStyle(color: ink, fontWeight: Weight.heavy))),
                          ])))),
            Expanded(child: child!),
          ]));
}
