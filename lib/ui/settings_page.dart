import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/info.dart';
import '../core/settings.dart';
import '../main.dart' show clearAllData;
import 'exercise_view.dart';
import 'info_page.dart';
import 'progress_page.dart';
import 'rhythm_view.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const T('Impostazioni')),
      body: ListenableBuilder(
          listenable: settings,
          builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
                const SectionTitle('Lingua'),
                Pills<String>(align: WrapAlignment.start, raw: true, label: 'Lingua', items: I18n.languages, value: settings.code, onPick: (v) => settings.update(() => settings.language = v)),
                const SectionTitle('Suono'),
                LabeledRow('Strumento', child: InstrumentPicker(value: settings.instrument, onPick: settings.setInstrument)),
                StringsPicker(settings.instrument),
                const ReferencePitch(),
                LabeledRow('Notazione musicale', child: Pills<String>(align: WrapAlignment.start, raw: true, items: const {'it': 'Do Re Mi', 'en': 'C D E'}, value: settings.notation, onPick: (v) => settings.update(() => settings.notation = v))),
                SwitchRow('Tema Chiaro', value: settings.light, onChanged: (v) => settings.update(() => settings.light = v)),
                const CalibrationPanel(null),
                const SectionTitle('I tuoi dati'),
                const SavePanel(),
                const _ClearData(),
                const SectionTitle('Informazioni'),
                for (final (icon, title, page) in <(IconData, String, Widget Function())>[
                  (Icons.help_outline, 'Guida', () => const InfoPage('Guida')),
                  (Icons.mail_outline, 'Suggerimenti', FeedbackPage.new),
                  (Icons.shield_outlined, 'Privacy', () => const InfoPage('Privacy')),
                  (Icons.copyright, 'Copyright', () => const InfoPage('Copyright')),
                ])
                  SectionTile(icon: Icon(icon), title: title, onTap: () => openPage(context, page())),
                SectionTile(icon: const Icon(Icons.description_outlined), title: 'Licenze', onTap: () => showLicensePage(context: context, applicationName: 'Studio Musicale', applicationVersion: appVersion, applicationLegalese: '© 2026 $author')),
                Padding(padding: const EdgeInsets.only(top: 12), child: Text('Studio Musicale $appVersion', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: context.c.muted))),
              ])));
}

class _ClearData extends StatefulWidget {
  const _ClearData();
  @override
  State<_ClearData> createState() => _ClearDataState();
}

class _ClearDataState extends State<_ClearData> {
  bool _done = false;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: _done
          ? T('Dati cancellati ✓', size: 13, weight: FontWeight.w700, color: context.c.good)
          : ConfirmButton('Cancella i dati salvati', confirm: 'Punteggi, progressi e scelte spariranno per sempre. Sicuro?', onConfirm: () async {
              await clearAllData();
              if (mounted) setState(() => _done = true);
            }));
}

/// La4 di riferimento: vale per strumenti, voce, bordoni e accordatore.
class ReferencePitch extends StatelessWidget {
  const ReferencePitch({super.key});
  static void _set(double v) => settings.update(() => settings.a4 = v.clamp(380, 480));
  @override
  Widget build(BuildContext context) => LabeledRow('La di riferimento',
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
        Stepper2(
            value: '${settings.a4.toStringAsFixed(settings.a4 % 1 == 0 ? 0 : 1)} Hz',
            less: 'Abbassa',
            more: 'Alza',
            onLess: settings.a4 > 380 ? () => _set(settings.a4 - 1) : null,
            onMore: settings.a4 < 480 ? () => _set(settings.a4 + 1) : null),
        if (settings.a4 != 440) Pill('Torna a 440 Hz', icon: Icon(Icons.restart_alt, color: context.c.accent), onTap: () => _set(440)),
      ]));
}
