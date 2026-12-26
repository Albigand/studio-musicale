import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/i18n.dart';
import '../core/info.dart';
import '../theme/theme.dart';
import 'shell.dart';
import 'widgets.dart';

class InfoPage extends StatelessWidget {
  const InfoPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final body = TextStyle(fontSize: Txt.body, height: 1.5, color: context.c.secondary);
    return SelectionArea(
        child: SubPage(id, children: [
          for (final s in infoPages[id]!)
            if (s.startsWith('# '))
              Padding(padding: const EdgeInsets.only(top: Gap.l, bottom: Gap.s), child: Semantics(header: true, child: T(s.substring(2), size: Txt.title, weight: Weight.heavy)))
            else if (s.startsWith('- '))
              Padding(
                  padding: const EdgeInsets.only(bottom: Gap.s),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.only(top: Gap.s, right: Gap.s), child: Container(width: 6, height: 6, decoration: BoxDecoration(color: context.c.accent, shape: BoxShape.circle))),
                    Expanded(child: Rich(s.substring(2), style: body)),
                  ]))
            else
              Padding(padding: const EdgeInsets.only(bottom: Gap.s), child: Rich(s, style: body)),
        ]));
  }
}

/// Suggerimenti: si scrive qui, l'invio passa dal programma di posta del telefono.
class FeedbackPage extends StatefulWidget {
  const FeedbackPage({super.key});
  @override
  State<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends State<FeedbackPage> {
  final _text = TextEditingController();
  String _status = '', _type = _types.first;
  static const _types = ['Segnalo un errore', 'Propongo un\'idea', 'Contenuto musicale da correggere', 'Altro'];
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _body => '${_text.text.trim()}\n\n— Studio Musicale $appVersion (${lang.code})';
  void _say(String s) => mounted ? setState(() => _status = s) : null;

  Future<void> _send() async {
    if (_text.text.trim().isEmpty) return _say('Scrivi prima il messaggio.');
    final uri = Uri.parse('mailto:$contactEmail?subject=${Uri.encodeComponent('[Studio Musicale] ${tr(_type)}')}&body=${Uri.encodeComponent(_body)}');
    var ok = false;
    try {
      ok = await launchUrl(uri);
    } on PlatformException {
      ok = false;
    }
    _say(ok ? 'Si è aperto il tuo programma di posta: controlla e premi Invia. Se non si apre, usa «Copia testo».' : 'Nessun programma di posta trovato: usa «Copia testo» e scrivi a mano.');
  }

  Future<void> _copy() async {
    if (_text.text.trim().isEmpty) return _say('Scrivi prima il messaggio.');
    await Clipboard.setData(ClipboardData(text: _body));
    _say('Testo copiato negli appunti.');
  }

  @override
  Widget build(BuildContext context) => SubPage('Suggerimenti', children: [
        T('Hai trovato un errore, o ti manca un esercizio? Scrivimelo qui.', size: Txt.body, color: context.c.secondary),
        const SizedBox(height: Gap.m),
        Select<String>('Tipo di messaggio', items: {for (final x in _types) x: x}, value: _type, onPick: (v) => setState(() => _type = v)),
        const SizedBox(height: Gap.s),
        TextField(controller: _text, minLines: 5, maxLines: 10, maxLength: 1500, textCapitalization: TextCapitalization.sentences, decoration: fieldStyle(context, 'Messaggio')),
        const SizedBox(height: Gap.s),
        T('Se mi scrivi ricevo il tuo indirizzo email. Come lo uso e come dire di no:', size: Txt.small, color: context.c.secondary),
        const SizedBox(height: Gap.s),
        SecondaryButton('Privacy', icon: Icons.shield_outlined, onTap: () => openPage(context, const InfoPage('Privacy'))),
        const SizedBox(height: Gap.m),
        PrimaryButton('Prepara l\'email', icon: Icons.mail_outline, onTap: _send),
        const SizedBox(height: Gap.s),
        SecondaryButton('Copia testo', icon: Icons.copy, onTap: _copy),
        const SizedBox(height: Gap.s),
        Semantics(liveRegion: true, child: T(_status.isEmpty ? 'Niente viene spedito in automatico: il messaggio parte solo quando lo invii tu.' : _status, size: Txt.small, color: _status.isEmpty ? context.c.muted : context.c.accent)),
        const SizedBox(height: Gap.s),
        SelectableText(contactEmail, style: TextStyle(fontSize: Txt.small, color: context.c.secondary)),
      ]);
}
