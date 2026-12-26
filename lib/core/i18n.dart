/// Traduzioni: la chiave è la frase italiana del sito. {} = parte variabile, {#} = numero.
/// Porta di `Lang` in index.html: stesso ordine di ricerca, stessi risultati.
class I18n {
  I18n(this.code, [List<String> keys = const [], List<String>? table]) {
    if (table == null) return;
    _table = true;
    for (var i = 0; i < keys.length; i++) {
      final k = keys[i];
      if (!_hole.hasMatch(k)) {
        _words[k] = table[i];
        continue;
      }
      final re = StringBuffer('^');
      var last = 0;
      for (final m in _hole.allMatches(k)) {
        re.write(RegExp.escape(k.substring(last, m.start)));
        re.write(m[0] == '{}' ? '(.*?)' : r'(\d[\d.,:/]*)');
        last = m.end;
      }
      re.write('${RegExp.escape(k.substring(last))}\$');
      _patterns.add((RegExp('$re'), table[i], k.replaceAll(_hole, '').length + (k.contains('{#}') ? 20 : 0), i));
    }
    _patterns.sort((a, b) => b.$3 != a.$3 ? b.$3 - a.$3 : a.$4 - b.$4);
  }

  static const languages = {'en': 'English', 'it': 'Italiano', 'fr': 'Français', 'de': 'Deutsch', 'es': 'Español', 'pt': 'Português'};
  static final _hole = RegExp(r'\{#?\}');
  static final _spaces = RegExp(r'\s+');
  static final _word = RegExp('[A-Za-zÀ-ÿ]{2}');
  static final _note = RegExp(r'^(Do|Re|Mi|Fa|Sol|La|Si|Ré|Dó|Fá|Lá)?[♯♭]?-?\d*$');
  static final _edge = RegExp(r'^([^\p{L}\d<{«(♭♯]*)(.*?)([^\p{L}\d>}»)!?.…%♭♯:;,]*)$', unicode: true);
  static final _slot = RegExp(r'\{(\d?)\}');

  final String code;
  bool _table = false;
  final _words = <String, String>{};
  final _patterns = <(RegExp, String, int, int)>[];
  final _cache = <String, String?>{};

  /// Frasi senza traduzione incontrate durante l'uso: i test pretendono che resti vuoto.
  final misses = <String>{};

  static String clean(String s) => s.replaceAll(_spaces, ' ').trim();
  static bool skip(String s) => !_word.hasMatch(s) || _note.hasMatch(s);

  String? look(String s) {
    final w = _words[s];
    if (w != null) return w;
    if (_cache.containsKey(s)) return _cache[s];
    final e = _edge.firstMatch(s);
    if (e != null && (e[1]!.isNotEmpty || e[3]!.isNotEmpty) && e[2]!.isNotEmpty) {
      final o = look(e[2]!);
      if (o != null) return '${e[1]}$o${e[3]}';
    }
    String? out;
    for (final (re, to, _, _) in _patterns) {
      final m = re.firstMatch(s);
      if (m == null) continue;
      var k = 0;
      out = to.replaceAllMapped(_slot, (h) {
        final n = h[1]!.isEmpty ? ++k : int.parse(h[1]!);
        final g = n <= m.groupCount ? m[n] ?? '' : '', c = clean(g);
        return c.isNotEmpty && !skip(c) ? g.replaceFirst(c, _part(c)) : g;
      });
      break;
    }
    if (_cache.length > 4000) _cache.clear();
    return _cache[s] = out;
  }

  String _part(String c) {
    final o = look(c);
    if (o == null) misses.add('~ $c');
    return o ?? c;
  }

  String t(String str) {
    if (!_table) return str;
    final s = clean(str);
    if (s.isEmpty || skip(s)) return str;
    final out = look(s);
    if (out == null) {
      misses.add(s);
      return str;
    }
    return '${RegExp(r'^\s*').stringMatch(str)}$out${RegExp(r'\s*$').stringMatch(str)}';
  }
}

I18n lang = I18n('it');

/// Traduce una frase italiana del sito, già completa dei suoi valori.
String tr(String s) => lang.t(s);

/// Numeri scritti come nella lingua scelta: virgola o punto per i decimali, separatore delle migliaia.
String decimal(String s) => lang.code == 'en' ? s : s.replaceFirst('.', ',');
String thousands(int n) => '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => switch (lang.code) { 'en' => ',', 'fr' => '\u202f', _ => '.' });
