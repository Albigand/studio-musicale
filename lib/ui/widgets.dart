import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/i18n.dart';
import '../core/music.dart';
import 'theme.dart';
import 'whole_words.dart';

final _tag = RegExp(r'<(/?)(strong|b|em|i|kbd|code|s)>|<br ?/?>');

/// Testo con i pochi segni HTML usati dal sito: grassetto, corsivo, tasti.
class Rich extends StatelessWidget {
  const Rich(this.text, {super.key, this.style, this.align, this.translate = true});
  final String text;
  final TextStyle? style;
  final TextAlign? align;
  final bool translate;

  @override
  Widget build(BuildContext context) {
    final s = (translate ? tr(text) : text).replaceAll('&amp;', '&').replaceAll('&nbsp;', ' '), spans = <InlineSpan>[], open = <String>[];
    var last = 0;
    void add(String t) {
      if (t.isEmpty) return;
      spans.add(TextSpan(
          text: t,
          style: TextStyle(
              fontWeight: open.any((o) => o == 'strong' || o == 'b' || o == 'kbd') ? FontWeight.w800 : null,
              fontStyle: open.any((o) => o == 'em' || o == 'i') ? FontStyle.italic : null,
              decoration: open.contains('s') ? TextDecoration.lineThrough : null)));
    }

    for (final m in _tag.allMatches(s)) {
      add(s.substring(last, m.start));
      last = m.end;
      if (m[2] == null) {
        add('\n');
      } else if (m[1]!.isEmpty) {
        open.add(m[2]!);
      } else {
        open.remove(m[2]);
      }
    }
    add(s.substring(last));
    return Text.rich(TextSpan(children: spans), style: style, textAlign: align);
  }
}

/// Testo tradotto.
class T extends StatelessWidget {
  const T(this.text, {super.key, this.size, this.weight, this.color, this.align, this.lines, this.raw = false});

  /// Testo già tradotto.
  final bool raw;
  final String text;
  final double? size;
  final FontWeight? weight;
  final Color? color;
  final TextAlign? align;
  final int? lines;
  @override
  Widget build(BuildContext context) {
    final t = Text(raw ? text : tr(text), textAlign: align, maxLines: lines, overflow: lines == null ? null : TextOverflow.ellipsis, style: TextStyle(fontSize: size, fontWeight: weight, color: color ?? context.c.primary));
    return lines == null ? WholeWords(child: t) : t;
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(color: color ?? context.c.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: context.c.border)),
      child: child);
}

/// Superficie da toccare: ombra d'inchiostro, bordo, ruolo per i lettori di schermo.
class Tap extends StatelessWidget {
  const Tap({super.key, required this.child, required this.onTap, this.color, this.gradient, this.border, this.radius = 14, this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10), this.selected, this.label, this.minHeight = 48});
  final Widget child;
  final VoidCallback? onTap;
  final Color? color, border;
  final Gradient? gradient;
  final double radius, minHeight;
  final EdgeInsets padding;
  final bool? selected;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      label: label == null ? null : tr(label!),
      excludeSemantics: label != null,
      onTap: label != null ? onTap : null,
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(color: gradient == null ? color ?? context.c.control : null, gradient: gradient, borderRadius: r, border: Border.all(color: border ?? context.c.subtle)),
            child: InkWell(
                borderRadius: r,
                onTap: onTap,
                child: ConstrainedBox(constraints: BoxConstraints(minHeight: minHeight, minWidth: 48), child: Padding(padding: padding, child: Center(widthFactor: 1, heightFactor: 1, child: child)))),
          ),
        ),
      ),
    );
  }
}

/// Pillola: scelta singola fra poche voci.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.onTap, this.on = false, this.color = amber, this.raw = false, this.label, this.icon});
  final String text;
  final VoidCallback? onTap;
  final bool on, raw;
  final Color color;
  final String? label;
  final Widget? icon;
  @override
  Widget build(BuildContext context) {
    final fg = on ? (color == amber ? ink : Colors.white) : context.c.primary;
    return Tap(
        onTap: onTap,
        selected: on,
        label: label,
        radius: 22,
        color: on ? color : null,
        border: on ? color : null,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[IconTheme(data: IconThemeData(color: fg, size: 18), child: icon!), const SizedBox(width: 6)],
          Flexible(child: T(text, raw: raw, align: TextAlign.center, size: 13, weight: FontWeight.w700, color: fg)),
        ]));
  }
}

class Pills<V> extends StatelessWidget {
  const Pills({super.key, required this.items, required this.value, required this.onPick, this.color = amber, this.raw = false, this.label, this.align = WrapAlignment.center});
  final Map<V, String> items;
  final V? value;
  final void Function(V) onPick;
  final Color color;
  final bool raw;
  final String? label;
  final WrapAlignment align;
  @override
  Widget build(BuildContext context) => Semantics(
      container: true,
      label: label == null ? null : tr(label!),
      child: Wrap(alignment: align, spacing: 6, runSpacing: 6, children: [for (final e in items.entries) Pill(e.value, raw: raw, on: e.key == value, color: color, onTap: () => onPick(e.key))]));
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton(this.text, {super.key, required this.onTap, this.icon = Icons.volume_up_rounded, this.busy});
  final String text;
  final VoidCallback? onTap;
  final IconData icon;

  /// Barrette «sta suonando»; null = pulsante che non suona.
  final bool? busy;
  @override
  Widget build(BuildContext context) => Tap(
      onTap: onTap,
      radius: 18,
      minHeight: 54,
      border: Colors.transparent,
      gradient: const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFF97316)]),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: ink, size: 24),
        const SizedBox(width: 10),
        Flexible(child: T(text, align: TextAlign.center, size: 16, weight: FontWeight.w800, color: ink)),
        if (busy != null) ...[const SizedBox(width: 10), ExcludeSemantics(child: Waves(on: busy!))],
      ]));
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton(this.text, {super.key, required this.onTap, this.icon, this.highlight = false});
  final String text;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Tap(
      onTap: onTap,
      radius: 16,
      minHeight: 48,
      color: highlight ? amber : null,
      border: highlight ? amber : null,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 19, color: highlight ? ink : context.c.accent), const SizedBox(width: 8)],
        Flexible(child: T(text, align: TextAlign.center, size: 14, weight: FontWeight.w700, color: highlight ? ink : context.c.primary)),
      ]));
}

/// Le quattro barrette che si muovono mentre suona.
class Waves extends StatefulWidget {
  const Waves({super.key, required this.on});
  final bool on;
  @override
  State<Waves> createState() => _WavesState();
}

class _WavesState extends State<Waves> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Waves old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() => widget.on && !MediaQuery.disableAnimationsOf(context) ? (_a.isAnimating ? null : _a.repeat()) : _a.stop();
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: SizedBox(width: 20, height: 18, child: AnimatedBuilder(
      animation: _a,
      builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
            for (final d in const [0.0, 0.23, 0.46, 0.15])
              Container(
                  width: 3,
                  height: 18 * (widget.on ? 0.35 + 0.65 * (1 - (2 * ((_a.value + d) % 1) - 1).abs()) : 0.45),
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  decoration: BoxDecoration(color: ink.withValues(alpha: widget.on ? 0.9 : 0.3), borderRadius: BorderRadius.circular(2))),
          ]))));
}

/// Icona disegnata dello strumento, dai tracciati del sito.
class InstrumentIcon extends StatelessWidget {
  const InstrumentIcon(this.id, {super.key, this.size = 22, this.color});
  final String id;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final col = color ?? IconTheme.of(context).color ?? context.c.primary;
    return SvgPicture.string(
        '<svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">${(data['icons'][id] as String).replaceAll('currentColor', '#000')}</svg>',
        width: size,
        height: size,
        excludeFromSemantics: true,
        colorFilter: ColorFilter.mode(col, BlendMode.srcIn));
  }
}

enum Mark { root, correct, wrong, hint }

/// Risposta fra cui scegliere, con lo stato dopo il tocco.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({super.key, required this.title, this.sub, this.badge, this.mark, required this.onTap, this.rawTitle = false});
  final String title;
  final String? sub, badge;
  final Mark? mark;
  final VoidCallback onTap;
  final bool rawTitle;
  @override
  Widget build(BuildContext context) {
    final fg = switch (mark) { null => context.c.primary, Mark.hint => const Color(0xFF111827), _ => Colors.white };
    return Tap(
      onTap: onTap,
      radius: 16,
      minHeight: 56,
      selected: mark == null ? null : mark == Mark.correct,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      gradient: switch (mark) {
        Mark.correct => const LinearGradient(colors: [Color(0xFF047857), Color(0xFF059669)]),
        Mark.wrong => const LinearGradient(colors: [Color(0xFFB91C1C), Color(0xFFDC2626)]),
        Mark.hint => const LinearGradient(colors: [Color(0xFFD97706), Color(0xFFF59E0B)]),
        _ => null,
      },
      border: switch (mark) { Mark.correct => const Color(0xFF6EE7B7), Mark.wrong => const Color(0xFFFCA5A5), Mark.hint => const Color(0xFFFDE68A), _ => null },
      child: SizedBox(
        width: double.infinity,
        child: Row(children: [
          Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            T(title, raw: rawTitle, size: 14, weight: FontWeight.w800, color: fg),
            if (sub != null) T(sub!, size: 12, color: fg.withValues(alpha: mark == null ? 0.72 : 0.95)),
          ])),
          if (mark == Mark.correct) Icon(Icons.check_circle, color: fg, size: 20) else if (mark == Mark.wrong) Icon(Icons.cancel, color: fg, size: 20),
          if (badge != null && mark == null)
            Container(
                margin: const EdgeInsets.only(left: 6),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: amber.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(6)),
                child: Text(badge!, softWrap: false, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: context.c.accent))),
        ]),
      ),
    );
  }
}

/// Griglia di risposte: una o due colonne secondo lo spazio e la grandezza del testo.
class ChoiceGrid extends StatelessWidget {
  const ChoiceGrid({super.key, required this.children, this.minWidth = 150});
  final List<Widget> children;
  final double minWidth;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final need = MediaQuery.textScalerOf(context).scale(minWidth), cols = (box.maxWidth / (need + 8)).floor().clamp(1, 3);
        return Column(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < children.length; i += cols)
            Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                child: IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var k = i; k < i + cols; k++) ...[if (k > i) const SizedBox(width: 8), Expanded(child: k < children.length ? children[k] : const SizedBox())],
                ]))),
        ]);
      });
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Semantics(header: true, child: Text(tr(text).toUpperCase(), style: TextStyle(fontSize: 12, letterSpacing: 0.6, fontWeight: FontWeight.w800, color: context.c.muted))));
}

/// Riga con etichetta e controllo; va a capo se non c'è spazio.
class LabeledRow extends StatelessWidget {
  const LabeledRow(this.label, {super.key, required this.child, this.info});
  final String label;
  final Widget child;
  final String? info;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        T(label, size: 13, weight: FontWeight.w700, color: context.c.secondary),
        const SizedBox(height: 6),
        child,
        if (info != null) Padding(padding: const EdgeInsets.only(top: 4), child: T(info!, size: 12, color: context.c.muted)),
      ]));
}

class SwitchRow extends StatelessWidget {
  const SwitchRow(this.label, {super.key, required this.value, required this.onChanged, this.info});
  final String label;
  final String? info;
  final bool value;
  final void Function(bool) onChanged;
  @override
  Widget build(BuildContext context) => SwitchListTile(
      contentPadding: EdgeInsets.zero, value: value, onChanged: onChanged, title: T(label, size: 14, weight: FontWeight.w600), subtitle: info == null ? null : T(info!, size: 12, color: context.c.muted));
}

/// Meno, valore, più.
class Stepper2 extends StatelessWidget {
  const Stepper2({super.key, required this.value, required this.onLess, required this.onMore, required this.less, required this.more});
  final String value, less, more;
  final VoidCallback? onLess, onMore;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Tap(onTap: onLess, label: less, padding: EdgeInsets.zero, child: Icon(Icons.remove, color: context.c.primary)),
        Flexible(child: Container(constraints: const BoxConstraints(minWidth: 92), padding: const EdgeInsets.symmetric(horizontal: 6), child: Text(value, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: context.c.accent)))),
        Tap(onTap: onMore, label: more, padding: EdgeInsets.zero, child: Icon(Icons.add, color: context.c.primary)),
      ]);
}

/// Scelta fra molte voci: menù a tendina.
class Select<V> extends StatelessWidget {
  const Select(this.label, {super.key, required this.items, required this.value, required this.onPick, this.raw = false});
  final String label;
  final Map<V, String> items;
  final V value;
  final bool raw;
  final void Function(V) onPick;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<V>(
      key: ValueKey((value, items.length)), // il valore può cambiare anche da fuori
      initialValue: value,
      isExpanded: true,
      itemHeight: null,
      menuMaxHeight: 420,
      dropdownColor: context.c.control,
      style: TextStyle(fontFamily: 'Inter', fontSize: 14, fontWeight: FontWeight.w600, color: context.c.primary),
      decoration: fieldStyle(context, label),
      items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(raw ? e.value : tr(e.value))))],
      selectedItemBuilder: (_) => [for (final e in items.values) Text(raw ? e : tr(e), maxLines: 1, overflow: TextOverflow.ellipsis)],
      onChanged: (v) => v is V ? onPick(v) : null);
}

InputDecoration fieldStyle(BuildContext context, String label) {
  OutlineInputBorder b(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c));
  return InputDecoration(
      labelText: tr(label),
      labelStyle: TextStyle(color: context.c.secondary),
      filled: true,
      fillColor: context.c.control,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: b(context.c.subtle),
      focusedBorder: b(context.c.accent));
}

/// Parte apribile, chiusa finché non serve.
class Fold extends StatelessWidget {
  const Fold(this.title, {super.key, required this.icon, required this.children, this.raw = false});
  final bool raw;
  final String title;
  final IconData icon;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
          color: context.c.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: context.c.border)),
          child: ExpansionTile(
              shape: const Border(),
              leading: Icon(icon, color: context.c.accent),
              title: T(title, raw: raw, size: 14, weight: FontWeight.w700),
              iconColor: context.c.secondary,
              collapsedIconColor: context.c.secondary,
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: children)));
}

/// Cursore con etichetta e valore sopra.
class LabeledSlider extends StatelessWidget {
  const LabeledSlider({super.key, required this.label, required this.value, required this.min, required this.max, required this.onChanged, this.divisions, this.name});
  final String label;
  final String? name;
  final double value, min, max;
  final int? divisions;
  final void Function(double)? onChanged;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.c.secondary)),
        Named(name ?? label, child: Slider(value: value.clamp(min, max), min: min, max: max, divisions: divisions, onChanged: onChanged, semanticFormatterCallback: (_) => label)),
      ]);
}

/// Dà il nome a un cursore: senza la fusione il lettore di schermo legge solo il valore.
class Named extends StatelessWidget {
  const Named(this.name, {super.key, required this.child});
  final String name;
  final Widget child;
  @override
  Widget build(BuildContext context) => MergeSemantics(child: Semantics(label: tr(name), child: child));
}

/// Una riga con qualcosa ai due estremi, che va a capo quando il testo è ingrandito.
class Ends extends StatelessWidget {
  const Ends(this.start, this.end, {super.key, this.icon});
  final Widget start, end;
  final Widget? icon;
  @override
  Widget build(BuildContext context) {
    final head = [if (icon != null) ...[icon!, const SizedBox(width: 10)]];
    if (MediaQuery.textScalerOf(context).scale(10) <= 13) return Row(children: [...head, Expanded(child: start), const SizedBox(width: 8), end]);
    return SizedBox(
        width: double.infinity,
        child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [...head, Flexible(child: start)]),
          end,
        ]));
  }
}

/// Pagina interna: titolo, larghezza comoda anche su tablet, niente sotto la tacca o la barra di navigazione.
class SubPage extends StatelessWidget {
  const SubPage(this.title, {super.key, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: T(title)),
      body: SafeArea(
          top: false,
          bottom: false,
          child: Center(
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + MediaQuery.paddingOf(context).bottom), children: children)))));
}

/// Ridisegna finché [on] è vero: a ogni fotogramma, o solo quando cambia [watch].
class Frames extends StatefulWidget {
  const Frames({super.key, required this.on, required this.builder, this.watch});
  final bool on;
  final Object? Function()? watch;
  final Widget Function(BuildContext) builder;
  @override
  State<Frames> createState() => _FramesState();
}

class _FramesState extends State<Frames> with SingleTickerProviderStateMixin {
  Object? _seen;
  late final _t = createTicker((_) {
    final now = widget.watch?.call();
    if (widget.watch == null || now != _seen) setState(() => _seen = now);
  });
  void _sync() => widget.on == _t.isActive ? null : (widget.on ? _t.start() : _t.stop());
  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(Frames oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => KeepAwake(on: widget.on, child: RepaintBoundary(child: widget.builder(context)));
}

/// Tiene acceso lo schermo finché [on] è vero, anche con più richieste insieme.
class KeepAwake extends StatefulWidget {
  const KeepAwake({super.key, required this.on, required this.child});
  final bool on;
  final Widget child;
  static int _wanted = 0;
  static void _add(int n) {
    final before = _wanted > 0;
    _wanted += n;
    if (before != _wanted > 0) WakelockPlus.toggle(enable: _wanted > 0).ignore();
  }

  @override
  State<KeepAwake> createState() => _KeepAwakeState();
}

class _KeepAwakeState extends State<KeepAwake> {
  bool _on = false;
  void _set(bool on) {
    if (on != _on) KeepAwake._add((_on = on) ? 1 : -1);
  }

  @override
  void initState() {
    super.initState();
    _set(widget.on);
  }

  @override
  void didUpdateWidget(KeepAwake oldWidget) {
    super.didUpdateWidget(oldWidget);
    _set(widget.on);
  }

  @override
  void dispose() {
    _set(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
