// privacy.html è l'informativa dell'app, parola per parola, per l'indirizzo pubblico chiesto dal Play Store.
// Dopo aver cambiato il testo in lib/core/info.dart: SCRIVI=1 tool/dev.sh test test/privacy_page_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/core/i18n.dart';
import 'package:studio_musicale/core/info.dart';
import 'package:studio_musicale/core/music.dart';
import 'package:studio_musicale/core/settings.dart';

String _html(String s) => const HtmlEscape(HtmlEscapeMode.element)
    .convert(tr(s))
    .replaceAll('&lt;strong&gt;', '<strong>')
    .replaceAll('&lt;/strong&gt;', '</strong>')
    .replaceAll(contactEmail, '<a href="mailto:$contactEmail">$contactEmail</a>')
    .replaceAllMapped(RegExp(r'garanteprivacy\.it|docs\.github\.com/[\w/-]+|policies\.google\.com/[\w/-]+'), (m) => '<a href="https://${m[0]}">${m[0]}</a>');

String _section(String code) {
  settings.language = code;
  settings.applyLanguage();
  final b = StringBuffer('<section id="$code" lang="$code">\n<h2>${_html('Informativa sulla privacy')}</h2>\n');
  var list = false;
  for (final s in infoPages['Privacy']!) {
    final item = s.startsWith('- ');
    if (item != list) b.writeln(item ? '<ul>' : '</ul>');
    list = item;
    b.writeln(s.startsWith('# ') ? '<h3>${_html(s.substring(2))}</h3>' : item ? '<li>${_html(s.substring(2))}</li>' : '<p>${_html(s)}</p>');
  }
  return '$b</section>\n';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('privacy.html dice le stesse cose dell\'app, in tutte le lingue', () async {
    await loadData();
    final codes = ['it', ...I18n.languages.keys.where((c) => c != 'it')], body = StringBuffer();
    for (final c in codes) {
      body.write(_section(c));
      expect(lang.misses.difference({'~ $author', '~ $contactEmail'}), isEmpty, reason: c);
    }
    final page = '''<!DOCTYPE html>
<!-- Generata da test/privacy_page_test.dart: non modificare a mano. -->
<html lang="it">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Privacy policy - Studio Musicale</title>
<style>
:root { color-scheme: light dark }
body { max-width: 42rem; margin: 0 auto; padding: 1.5rem; font: 1rem/1.6 system-ui, sans-serif; overflow-wrap: anywhere }
nav a { display: inline-block; padding: .75rem .75rem .75rem 0 }
section { padding-top: 1.5rem; margin-top: 1.5rem; border-top: 1px solid }
h1, h2, h3 { line-height: 1.25 }
</style>
</head>
<body>
<h1>Studio Musicale: privacy policy</h1>
<nav>${[for (final c in codes) '<a href="#$c" lang="$c">${I18n.languages[c]}</a>'].join('\n')}</nav>
$body</body>
</html>
''';
    final file = File('privacy.html');
    if (Platform.environment['SCRIVI'] != null) file.writeAsStringSync(page);
    expect(file.existsSync() ? file.readAsStringSync() : '', page, reason: 'privacy.html non è aggiornata: vedi il comando in cima al test');
  });
}
