import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/theme/theme.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
}

void main() {
  test('Valori di stile solo in lib/theme, niente gradienti decorativi', () {
    // Gli strumenti sono disegni di oggetti veri: legno, ottone, avorio. Tengono i loro materiali.
    const drawing = 'lib/ui/instrument.dart';
    final rules = {
      'colore scritto a mano': RegExp(r'\bColor\(0x|\bColors\.(?!transparent\b)'),
      'gradiente': RegExp(r'Gradient\b'),
      'ombra o alone': RegExp(r'BoxShadow|MaskFilter|blurRadius'),
      'maiuscolo forzato': RegExp(r'toUpperCase\(\)'),
      'grandezza scritta a mano': RegExp(r'\b(fontSize|size): \d'),
      'peso scritto a mano': RegExp(r'FontWeight\.'),
      'raggio scritto a mano': RegExp(r'Radius\.circular\(|\bradius: \d+[,)]'),
      'spazio scritto a mano': RegExp(r'SizedBox\((width|height): ([4-9]|[12]\d|3[0-2])\)'),
    };
    final found = <String>[];
    for (final f in [File('lib/main.dart'), ...Directory('lib/ui').listSync().whereType<File>()]) {
      if (f.path == drawing) continue;
      for (final (i, line) in f.readAsLinesSync().indexed) {
        for (final r in rules.entries) {
          if (r.value.hasMatch(line)) found.add('${f.path}:${i + 1} ${r.key}: ${line.trim()}');
        }
      }
    }
    expect(found, isEmpty, reason: found.join('\n'));
  });

  test('Ogni testo si legge: contrasto almeno 4,5 a 1', () {
    final low = <String>[];
    void check(String name, Color text, Color back) {
      final c = _contrast(text, back);
      if (c < 4.5) low.add('$name ${c.toStringAsFixed(2)}');
    }

    for (final (theme, p) in [('scuro', Palette.dark), ('chiaro', Palette.light)]) {
      for (final (b, back) in [('page', p.page), ('card', p.card), ('control', p.control)]) {
        for (final (t, text) in [('primary', p.primary), ('secondary', p.secondary), ('muted', p.muted), ('accent', p.accent), ('good', p.good), ('bad', p.bad)]) {
          check('$theme $t su $b', text, back);
        }
      }
    }
    check('ink su amber', ink, amber);
    for (final (n, fill) in [('indigo', indigo), ('goodFill', goodFill), ('badFill', badFill)]) {
      check('paper su $n', paper, fill);
    }
    for (final (i, c) in [Stage.text, Stage.grey, Stage.good, Stage.bad, Stage.hint, Stage.ahead, ...Stage.voices].indexed) {
      check('Stage $i', c, Stage.page);
    }
    for (final (fill, text) in [Stage.root, Stage.correct, Stage.wrong, Stage.answer]) {
      check('tasto $fill', text, fill);
    }
    expect(low, isEmpty, reason: low.join('\n'));
  });
}
