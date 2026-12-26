import 'package:flutter/material.dart';

/// Colori delle voci nei disegni.
const voiceColors = [Color(0xFFFBBF24), Color(0xFF38BDF8), Color(0xFFF472B6), Color(0xFF34D399)];
const amber = Color(0xFFF59E0B), indigo = Color(0xFF4F46E5), emerald = Color(0xFF10B981), red = Color(0xFFEF4444), sky = Color(0xFF38BDF8), ink = Color(0xFF030712);

/// Colori del sito, tema scuro e chiaro.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette(this.page, this.card, this.control, this.hover, this.well, this.border, this.subtle, this.primary, this.secondary, this.muted, this.accent, this.good, this.bad);
  final Color page, card, control, hover, well, border, subtle, primary, secondary, muted;

  /// Ambra, verde e rosso leggibili come testo sul fondo del tema.
  final Color accent, good, bad;
  static const dark = Palette(Color(0xFF0E1015), Color(0xFF161922), Color(0xFF1C202A), Color(0xFF2A303E), Color(0xFF0B0D12), Color(0xE61F2937), Color(0xCC374151), Color(0xFFF3F4F6),
      Color(0xFF9CA3AF), Color(0xFF8B94A3), Color(0xFFF59E0B), Color(0xFF34D399), Color(0xFFF87171));
  static const light = Palette(Color(0xFFF1F5F9), Color(0xFFFFFFFF), Color(0xFFE2E8F0), Color(0xFFCBD5E1), Color(0xFFE2E8F0), Color(0xF2CBD5E1), Color(0xCC94A3B8), Color(0xFF0F172A),
      Color(0xFF475569), Color(0xFF556274), Color(0xFF92400E), Color(0xFF047857), Color(0xFFB91C1C));
  @override
  Palette copyWith() => this;
  @override
  Palette lerp(Palette? other, double t) => t < 0.5 || other == null ? this : other;
}

extension PaletteOf on BuildContext {
  Palette get c => Theme.of(this).extension<Palette>()!;
}

ThemeData appTheme(bool light) {
  final p = light ? Palette.light : Palette.dark;
  final scheme = ColorScheme.fromSeed(seedColor: amber, brightness: light ? Brightness.light : Brightness.dark)
      .copyWith(primary: amber, onPrimary: ink, surface: p.card, onSurface: p.primary, onSurfaceVariant: p.secondary, outline: p.subtle, secondaryContainer: p.hover);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: p.page,
    extensions: [p],
    dividerTheme: DividerThemeData(color: p.border, space: 1),
    appBarTheme: AppBarTheme(
        backgroundColor: p.page, foregroundColor: p.primary, surfaceTintColor: Colors.transparent, titleTextStyle: TextStyle(fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w800, color: p.primary)),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: p.card, indicatorColor: amber.withValues(alpha: 0.2), surfaceTintColor: Colors.transparent, height: 66, labelTextStyle: WidgetStatePropertyAll(TextStyle(fontFamily: 'Inter', fontSize: 11, letterSpacing: 0, fontWeight: FontWeight.w600, color: p.primary))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.card, surfaceTintColor: Colors.transparent, showDragHandle: true),
    sliderTheme: SliderThemeData(activeTrackColor: p.accent, thumbColor: p.accent, inactiveTrackColor: p.subtle, overlayColor: p.accent.withValues(alpha: 0.15)),
    switchTheme: SwitchThemeData(thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? ink : p.secondary), trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? amber : p.hover)),
    snackBarTheme: SnackBarThemeData(backgroundColor: p.hover, contentTextStyle: TextStyle(color: p.primary, fontFamily: 'Inter')),
    splashFactory: InkSparkle.splashFactory,
  );
}
