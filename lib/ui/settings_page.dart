import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/settings.dart';
import 'exercise_view.dart';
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
              ])));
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
