import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
          radius: 18,
          minHeight: 52,
          color: mic.running ? const Color(0xFF047857) : const Color(0xFFBE123C),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(mic.running ? Icons.mic : Icons.mic_none, color: Colors.white),
            const SizedBox(width: 10),
            Flexible(child: T(mic.running ? 'Microfono Attivo (Stop)' : mic.starting ? 'Richiesta permesso…' : label, weight: FontWeight.w800, color: Colors.white, align: TextAlign.center)),
          ])));
}

/// Apre la pagina del telefono dove si danno i permessi all'app.
class PermissionButton extends StatelessWidget {
  const PermissionButton({super.key});
  @override
  Widget build(BuildContext context) =>
      SecondaryButton('Apri le impostazioni del telefono', icon: Icons.settings, onTap: () => const MethodChannel('studio_musicale/app').invokeMethod<void>('settings').ignore());
}
