# Design system di Studio Musicale

Lo stile è quello che l'app ha sempre avuto: fondo scuro, ambra, tavole disegnate. Qui sono scritte le regole che lo tengono uguale dappertutto.

- **Valori:** `lib/theme/tokens.dart` (colori fissi, misure) e `lib/theme/theme.dart` (tema scuro e chiaro).
- **Componenti:** `lib/ui/widgets.dart`. Prima di crearne uno nuovo, guarda se c'è già.
- **Guardia:** `test/design_test.dart` fallisce se un valore è scritto a mano fuori da `lib/theme` o se un testo non si legge.
- **Tavola:** `DESIGN_PNG=/percorso/tavola.png tool/dev.sh test --update-goldens test/design_sheet_test.dart` la ridisegna dai componenti veri.

## Colori

| Nome | A cosa serve |
|---|---|
| `amber` | L'azione da fare adesso e ciò che sta suonando. Testo sopra: `ink` |
| `indigo` | La modalità scelta dentro un esercizio. Mai per un'azione. Testo sopra: `paper` |
| `goodFill`, `badFill` | Risposta giusta e sbagliata, microfono acceso e spento. Testo sopra: `paper` |
| `amberTint`, `goodTint` | Riga o casella attiva |
| `context.c.*` | Fondi, bordi e testi che cambiano col tema. `accent`, `good`, `bad` sono le versioni leggibili come testo |
| `Stage.*` | Tavole disegnate: cerchi del ritmo, grafico della voce, accordatore. Scure in tutti e due i temi |

Giusto e sbagliato hanno sempre anche un'icona o una parola: il colore da solo non basta a chi non distingue rosso e verde.

## Testo

Carattere unico: Inter. Otto grandezze (`Txt`): 11, 12, 13, 14, 16, 20, 26, 52. Tre pesi oltre al normale (`Weight`): 600, 700, 800. Titoli in maiuscole e minuscole normali.

## Misure

- Spazi (`Gap`): 4, 8, 12, 16, 24, 32.
- Raggi (`Radii`): 8 per i dettagli, 14 per ciò che si tocca, 20 per i riquadri, pillola per le scelte.
- Tocco (`Touch`): mai meno di 48; 56 per il pulsante principale.
- Movimento (`Motion`): 60, 150, 260 millisecondi. Chi ha chiesto meno animazioni non le vede.

## Cosa non si fa

- Gradienti, ombre e aloni decorativi. La profondità viene dai due toni di fondo.
- Icone chiuse in un quadratino colorato.
- Titoletti tutti in maiuscolo.
- Un colore nuovo per una schermata sola.

## Eccezioni volute

- `lib/ui/instrument.dart`: tasti, legno e ottone sono disegni di oggetti veri e tengono le loro sfumature. I tasti evidenziati no: sono a tinta piatta.
- `lib/lessons/`: i video delle lezioni sono opere a sé, identici a quelli del sito.
