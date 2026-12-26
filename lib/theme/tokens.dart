import 'package:flutter/material.dart';

/// Unico posto con codici colore, grandezze, spazi e raggi. Regole e motivi in DESIGN.md;
/// test/design_test.dart rifiuta i valori scritti a mano altrove.

// ------------------------------------------------------------------ colori fissi, uguali nei due temi

/// Azione e «sta suonando». Il testo sopra è sempre [ink].
const amber = Color(0xFFF59E0B);
const ink = Color(0xFF030712);

/// Scelta della modalità di un esercizio: mai per un'azione. Testo [paper].
const indigo = Color(0xFF4F46E5);
const paper = Color(0xFFFFFFFF);

/// Fondi pieni con testo [paper].
const goodFill = Color(0xFF047857), badFill = Color(0xFFB91C1C);

/// Velature: riga attiva, casella accesa, nota già presa.
const amberTint = Color(0x2EF59E0B), goodTint = Color(0x2E10B981);

/// Tavole disegnate (cerchi, grafici, accordatore): fondo scuro in tutti e due i temi.
abstract final class Stage {
  static const page = Color(0xFF0B0E14), video = Color(0xFF0E1015), lane = Color(0xFF151B27), text = Color(0xFFF8FAFC), grey = Color(0xFF94A3B8), dim = Color(0xFF475569);
  static const good = Color(0xFF34D399), bad = Color(0xFFF87171), hint = Color(0xFFFDE047), ahead = Color(0xFF818CF8);

  /// Voci di un ritmo, nell'ordine.
  static const voices = [Color(0xFFFBBF24), Color(0xFF38BDF8), Color(0xFFF472B6), Color(0xFF34D399)];

  /// Tasto o corda evidenziati: fondo e testo.
  static const root = (amber, Color(0xFF111827)), correct = (Color(0xFF22C55E), Color(0xFF052E16)), wrong = (Color(0xFFDC2626), paper), answer = (Color(0xFFFACC15), Color(0xFF111827));
}

// ------------------------------------------------------------------ misure

/// Grandezze del testo.
abstract final class Txt {
  static const double micro = 11, caption = 12, small = 13, body = 14, title = 16, heading = 20, page = 26, huge = 52;
}

/// Pesi: normale (di serie), medio, forte, titolo.
abstract final class Weight {
  static const medium = FontWeight.w600, strong = FontWeight.w700, heavy = FontWeight.w800;
}

abstract final class IconSize {
  static const double small = 16, medium = 20, large = 24, hero = 48;
}

/// Spazi. Sotto i 4 punti sono ritocchi ottici e restano scritti dove servono.
abstract final class Gap {
  static const double xs = 4, s = 8, m = 12, l = 16, xl = 24, xxl = 32;
}

/// Raggi: dettaglio, cosa da toccare, riquadro, pillola.
abstract final class Radii {
  static const small = BorderRadius.all(Radius.circular(8)), control = BorderRadius.all(Radius.circular(14)), card = BorderRadius.all(Radius.circular(20)), pill = BorderRadius.all(Radius.circular(999));
}

/// Il dito non deve mai mancare il bersaglio.
abstract final class Touch {
  static const double min = 48, main = 56;
}

abstract final class Motion {
  static const press = Duration(milliseconds: 60), quick = Duration(milliseconds: 150), slow = Duration(milliseconds: 260);
}
