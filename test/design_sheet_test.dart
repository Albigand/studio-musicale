// Tavola del design system, disegnata con i token e i componenti veri. Comando in DESIGN.md.
// SCHERMATE=cartella con 1.png … 4.png aggiunge le foto dell'app.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studio_musicale/theme/theme.dart';
import 'package:studio_musicale/ui/widgets.dart';

import 'support/app.dart';

const _w = 1500.0;
String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.use, this.color, this.text);
  final String name, use;
  final Color color, text;
  @override
  Widget build(BuildContext context) => Expanded(
      child: Container(
          height: 132,
          padding: const EdgeInsets.all(Gap.m),
          color: color,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: TextStyle(fontSize: Txt.title, fontWeight: Weight.heavy, color: text)),
            Text(use, style: TextStyle(fontSize: Txt.small, color: text)),
            const Spacer(),
            Text(_hex(color), style: TextStyle(fontSize: Txt.small, fontWeight: Weight.medium, color: text)),
          ])));
}

Widget _strip(List<Widget> l) => ClipRRect(borderRadius: Radii.card, child: Row(children: l));

/// Gli stessi componenti nei due temi.
class _Kit extends StatelessWidget {
  const _Kit(this.name);
  final String name;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    void none() {}
    return Container(
        color: c.page,
        padding: const EdgeInsets.all(Gap.xxl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          T(name, raw: true, size: Txt.page, weight: Weight.heavy),
          const SizedBox(height: Gap.l),
          _strip([_Swatch('Fondo', 'pagina', c.page, c.primary), _Swatch('Riquadro', 'schede', c.card, c.primary), _Swatch('Controllo', 'pulsanti', c.control, c.primary), _Swatch('Testo', 'principale', c.primary, c.page), _Swatch('Testo 2', 'spiegazioni', c.secondary, c.page)]),
          const SizedBox(height: Gap.xl),
          Row(children: [PrimaryButton('Riascolta Nota', busy: false, onTap: none), const SizedBox(width: Gap.m), SecondaryButton('Prossima Nota', icon: Icons.chevron_right, highlight: true, onTap: none), const SizedBox(width: Gap.m), SecondaryButton('Riferimento', icon: Icons.play_circle_outline, onTap: none)]),
          const SizedBox(height: Gap.l),
          Pills<int>(align: WrapAlignment.start, raw: true, color: indigo, items: const {0: 'Semplice', 1: 'Poliritmia', 2: 'Il mio ritmo'}, value: 0, onPick: (_) {}),
          const SizedBox(height: Gap.s),
          Pills<int>(align: WrapAlignment.start, raw: true, items: const {0: 'Facile', 1: 'Medio', 2: 'Difficile'}, value: 1, onPick: (_) {}),
          const SizedBox(height: Gap.l),
          Row(children: [
            Expanded(child: ChoiceCard(title: 'Maggiore', sub: 'Giusta', mark: Mark.correct, onTap: none)),
            const SizedBox(width: Gap.s),
            Expanded(child: ChoiceCard(title: 'Minore', sub: 'Sbagliata', mark: Mark.wrong, onTap: none)),
            const SizedBox(width: Gap.s),
            Expanded(child: ChoiceCard(title: 'Diminuito', sub: 'Era questa', mark: Mark.hint, onTap: none)),
            const SizedBox(width: Gap.s),
            Expanded(child: ChoiceCard(title: 'Aumentato', sub: 'Da scegliere', onTap: none)),
          ]),
          const SizedBox(height: Gap.l),
          Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Ends(icon: Icon(Icons.local_fire_department, color: c.accent), const T('6 giorni di fila', raw: true, weight: Weight.heavy), T('Circa 8 minuti', raw: true, size: Txt.caption, color: c.secondary)),
            const SizedBox(height: Gap.s),
            SwitchRow('Includi il canto (serve il microfono)', value: true, onChanged: (_) {}),
            LabeledSlider(label: '100 BPM', value: 100, min: 40, max: 200, onChanged: (_) {}),
          ])),
        ]));
  }
}

void main() {
  final out = Platform.environment['DESIGN_PNG'], shots = Platform.environment['SCHERMATE'];
  testWidgets('Tavola del design system', skip: out == null, (t) async {
    await loadFonts();
    final height = shots == null ? 1640.0 : 2400.0;
    t.view
      ..devicePixelRatio = 2
      ..physicalSize = Size(_w * 2, height * 2);
    addTearDown(t.view.reset);
    final images = [if (shots != null) for (var i = 1; i <= 4; i++) MemoryImage(File('$shots/$i.png').readAsBytesSync())];
    Widget themed(bool light, Widget child) => Theme(data: appTheme(light), child: Material(child: child));
    final p = Palette.light;
    Widget h(String s) => Padding(padding: const EdgeInsets.only(top: Gap.xxl, bottom: Gap.m), child: Text(s, style: TextStyle(fontSize: Txt.page, fontWeight: Weight.heavy, color: p.primary)));
    Widget sample(double size, String use) => Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          SizedBox(width: 48, child: Text('${size.round()}', style: TextStyle(fontSize: Txt.small, color: p.secondary))),
          Text(use, style: TextStyle(fontSize: size, height: 1.3, fontWeight: size >= Txt.title ? Weight.heavy : FontWeight.w400, color: p.primary)),
        ]);
    Widget rule(String title, String text) => Expanded(child: Padding(padding: const EdgeInsets.only(right: Gap.xl), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: TextStyle(fontSize: Txt.title, fontWeight: Weight.heavy, color: p.primary)), const SizedBox(height: Gap.xs), Text(text, style: TextStyle(fontSize: Txt.body, height: 1.4, color: p.secondary))])));
    await t.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(true),
        home: Material(
            color: paper,
            child: Padding(
                padding: const EdgeInsets.all(48),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Studio Musicale', style: TextStyle(fontSize: Txt.huge, height: 1.1, fontWeight: Weight.heavy, color: p.primary)),
                  Text('Il design system: lo stile di sempre, con regole scritte', style: TextStyle(fontSize: Txt.heading, color: p.secondary)),
                  h('Colori con un significato'),
                  _strip([
                    const _Swatch('Ambra', 'azione, sta suonando', amber, ink),
                    const _Swatch('Indaco', 'modalità scelta', indigo, paper),
                    const _Swatch('Verde', 'giusto', goodFill, paper),
                    const _Swatch('Rosso', 'sbagliato', badFill, paper),
                    const _Swatch('Tavola', 'cerchi e grafici', Stage.page, Stage.text),
                    for (final (i, c) in Stage.voices.indexed) _Swatch('Voce ${i + 1}', 'nei ritmi', c, ink),
                  ]),
                  h('Componenti, tema scuro e chiaro'),
                  ClipRRect(borderRadius: Radii.card, child: Container(foregroundDecoration: BoxDecoration(borderRadius: Radii.card, border: Border.all(color: p.border)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: themed(false, const _Kit('Scuro'))), Expanded(child: themed(true, const _Kit('Chiaro')))]))),
                  if (images.isNotEmpty) ...[
                    h('Nell\'app'),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [for (final i in images) ClipRRect(borderRadius: Radii.card, child: Container(foregroundDecoration: BoxDecoration(borderRadius: Radii.card, border: Border.all(color: p.subtle)), child: Image(image: i, width: 328, height: 690, fit: BoxFit.cover, alignment: Alignment.topCenter)))]),
                  ],
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      h('Testo: Inter, otto grandezze'),
                      sample(Txt.huge, '100 BPM'),
                      sample(Txt.page, 'Titolo della scheda'),
                      sample(Txt.heading, 'Titolo del riquadro'),
                      sample(Txt.title, 'Pulsante, voce di elenco'),
                      sample(Txt.body, 'Testo normale'),
                      sample(Txt.small, 'Spiegazione'),
                      sample(Txt.caption, 'Nota a margine'),
                      sample(Txt.micro, 'Etichetta'),
                    ])),
                    Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      h('Forme e spazi'),
                      Row(children: [
                        for (final (r, n) in [(Radii.small, '8 dettaglio'), (Radii.control, '14 si tocca'), (Radii.card, '20 riquadro'), (Radii.pill, 'pillola')])
                          Padding(padding: const EdgeInsets.only(right: Gap.l), child: Container(width: 140, height: 72, alignment: Alignment.center, decoration: BoxDecoration(color: p.control, borderRadius: r, border: Border.all(color: p.subtle)), child: Text(n, style: TextStyle(fontSize: Txt.small, fontWeight: Weight.strong, color: p.primary)))),
                      ]),
                      const SizedBox(height: Gap.l),
                      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        for (final g in const [Gap.xs, Gap.s, Gap.m, Gap.l, Gap.xl, Gap.xxl])
                          Padding(padding: const EdgeInsets.only(right: Gap.xl), child: Column(children: [Container(width: g, height: g, color: amber), const SizedBox(height: Gap.xs), Text('${g.round()}', style: TextStyle(fontSize: Txt.small, color: p.secondary))])),
                      ]),
                      const SizedBox(height: Gap.xl),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [rule('Tinte piatte', 'Niente gradienti né aloni. Restano solo nei disegni di strumenti e lezioni.'), rule('Mai solo il colore', 'Giusto e sbagliato hanno anche icona o parola.')]),
                      const SizedBox(height: Gap.l),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [rule('Si legge sempre', 'Contrasto minimo 4,5 a 1, controllato da un test.'), rule('Si tocca bene', 'Pulsanti alti almeno 48 punti.')]),
                    ])),
                  ]),
                ])))));
    for (final i in images) {
      await t.runAsync(() => precacheImage(i, t.element(find.byType(MaterialApp))));
    }
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(out!));
  });
}
