import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/theme.dart';
import '../audio/mic.dart';
import 'widgets.dart';

/// Pulsante del microfono: rosso per attivare, verde mentre ascolta.
class MicButton extends StatelessWidget {
  const MicButton(this.mic, {super.key, required this.onTap, this.label = 'Attiva Microfono'});
  final PitchTracker mic;
  final VoidCallback onTap;
  final String label;
  @override
  Widget build(BuildContext context) => KeepAwake(
      on: mic.running,
      child: Tap(
          onTap: onTap,
          radius: Radii.control,
          minHeight: 52,
          color: mic.running ? goodFill : badFill,
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(mic.running ? Icons.mic : Icons.mic_none, color: paper),
            const SizedBox(width: Gap.s),
            Flexible(child: T(mic.running ? 'Microfono Attivo (Stop)' : mic.starting ? 'Richiesta permesso…' : label, weight: Weight.heavy, color: paper, align: TextAlign.center)),
          ])));
}

/// Apre la pagina del telefono dove si danno i permessi all'app.
class PermissionButton extends StatelessWidget {
  const PermissionButton({super.key});
  @override
  Widget build(BuildContext context) =>
      SecondaryButton('Apri le impostazioni del telefono', icon: Icons.settings, onTap: () => const MethodChannel('studio_musicale/app').invokeMethod<void>('settings').ignore());
}
