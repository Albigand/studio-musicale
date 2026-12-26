import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const appVersion = '4.1.0', author = 'Alberto Gandolfi', contactEmail = 'alberto.gandolfi05@gmail.com';

/// Testi delle pagine informative, dal sito e adattati all'app. '#' = titoletto, '-' = voce d'elenco.
const infoPages = <String, List<String>>{
  'Guida': [
    '# Da dove comincio?',
    'Dieci minuti al giorno valgono più di un\'ora alla settimana. Parti da <strong>Note Singole</strong> in Facile, ascolta prima la nota di riferimento e prova a cantare mentalmente la distanza.',
    '# Le sezioni',
    '- <strong>Oggi</strong>: cinque esercizi diversi ogni giorno, circa dieci minuti, scelti in base a ciò che sbagli.',
    '- <strong>Il Mio Strumento</strong>: scegli che cosa suoni e gli esercizi diventano su misura, anche quelli del giorno: corde a vuoto, note sul manico, intonazione, rivolti, note traspositrici.',
    '- <strong>Lezioni</strong>: trenta video da meno di un minuto sulle idee più belle della musica, in sei lingue.',
    '- <strong>Progressi</strong>: quanto ti alleni, cosa ti riesce e cosa ripassare.',
    '- <strong>Note Singole</strong>: ascolta una nota e trovala sullo strumento.',
    '- <strong>Intervalli</strong>: trova la distanza richiesta oppure riconosci due note suonate insieme.',
    '- <strong>Accordi</strong>: distingui maggiore, minore, diminuito, settime…',
    '- <strong>Dettato Melodico</strong>: ascolta una melodia e ricostruiscila sullo strumento.',
    '- <strong>Giri di Accordi</strong>: riconosci i giri più usati nelle canzoni.',
    '- <strong>Intonazione Voce</strong>: canta una nota, un intervallo su un bordone, scale e modi oppure una melodia, e guarda sul grafico quanto sei centrato.',
    '- <strong>Ritmi</strong>: guarda la forma dei ritmi, riconoscili a orecchio, ricostruiscili e suonali a tempo. Puoi scegliere il tempo della battuta, da 2/4 a 13/8 e oltre.',
    '- <strong>Dal Ritmo alla Nota</strong>: accelera un battito e scopri come nascono note, intervalli e accordi.',
    '- <strong>Metronomo</strong>: imposta i BPM o battili tu. Può suonare poliritmie e i ritmi che disegni in «Ritmi», tacere ogni tanto per vedere se tieni il tempo, e cambiare velocità da solo. Continua anche a schermo spento.',
    '- <strong>Accordatore</strong>: accorda col microfono o a orecchio. Scegli lo strumento, il numero di corde e l\'accordatura.',
    '# La di riferimento',
    'La frequenza del La, nelle Impostazioni, vale per tutta l\'app: strumenti, voce, bordoni e accordatore.',
    '# Salvare e condividere un ritmo',
    'In «Ritmi → Esplora» apri «Salva e condividi». «Copia per un amico» prepara un messaggio con un codice: chi lo riceve lo incolla nello stesso punto e sente il tuo ritmo.',
    '# Tempi della battuta',
    'Nel 4/4 i battiti sono quattro, nel 3/4 tre. Nel 6/8 sono due, ognuno diviso in tre. I tempi irregolari come 5/8, 7/8 o 13/8 si contano a gruppi di due e di tre: 7/8 può essere 2+2+3, 2+3+2 oppure 3+2+2, e cambiando gli accenti cambia il ritmo.',
    '# Ritmi e ritardo del suono',
    'Se la lancetta sembra in anticipo sul suono, di solito dipende da cuffie Bluetooth o casse senza fili. Nelle Impostazioni apri «Suono e lancetta non vanno insieme?» e fai la taratura.',
    '# Punteggi',
    'La precisione conta solo il primo tentativo. Ogni risposta giusta di fila vale qualche punto in più.',
    '# Nota precedente',
    'In «Note Singole» accendi «Mostra la nota precedente» per confrontare ogni suono con quello di prima: puoi riascoltarlo e lo vedi segnato sullo strumento.',
    '# Non si sente nulla?',
    'Alza il volume dei contenuti multimediali, non quello della suoneria, e controlla che il telefono non sia collegato a cuffie o casse Bluetooth.',
  ],
  'Privacy': [
    'Informativa sulla privacy dell\'app Studio Musicale per Android, aggiornata il 26 dicembre 2026.',
    'Titolare del trattamento (chi decide come usare i dati): <strong>$author</strong>. Contatto: <strong>$contactEmail</strong>.',
    '# In breve',
    '- Non serve registrarsi. So chi sei solo se mi scrivi, lasci una recensione o provi l\'app come tester.',
    '- L\'app non contiene pubblicità, statistiche d\'uso o strumenti che seguono chi la usa.',
    '- L\'app funziona senza Internet e non ha nemmeno il permesso di usarlo: da sola non può inviare nulla.',
    '# Cosa resta sul tuo telefono',
    'Punteggi, progressi, programma del giorno, lezioni viste, strumento e lingua scelti, ritmi superati e salvati, difficoltà, notazione, preferenze di suono, video e accordatore, taratura del ritardo e tema chiaro o scuro sono salvati nella memoria dell\'app, solo per farteli ritrovare. L\'app non li trasmette a nessuno. Cambiando telefono, Android può copiarli su quello nuovo.',
    'Stanno nello spazio riservato all\'app, che le altre app non possono leggere, e io non posso vederli. Se copi un salvataggio o un ritmo, finisce negli appunti del telefono e decidi tu a chi darlo.',
    'Puoi cancellarli quando vuoi con «Cancella i dati salvati», nelle Impostazioni: resta solo la lingua. Se disinstalli l\'app si cancellano: per tenerli, copia prima il salvataggio.',
    '# Microfono',
    'Si attiva solo in «Intonazione Voce», «Accordatore» e negli esercizi di canto del programma del giorno e del ripasso, se dai il permesso, e si spegne quando esci dalla schermata o l\'app non è più visibile. L\'audio è analizzato in tempo reale sul telefono per calcolare l\'altezza della nota: non viene registrato né inviato, e non serve a riconoscerti.',
    '# Notifiche',
    'Servono solo a mostrare il pulsante «Ferma» quando il metronomo suona a schermo spento. Se non le permetti, il metronomo funziona lo stesso.',
    '# Se mi scrivi',
    'Scrivermi è facoltativo. Se invii un suggerimento ricevo il tuo indirizzo email, il nome collegato alla tua casella e il messaggio, che riporta anche versione dell\'app e lingua: lo vedi tutto prima di inviarlo. Uso questi dati solo per risponderti e migliorare l\'app: la legge me lo permette perché è un mio legittimo interesse. Li cancello entro 12 mesi dall\'ultimo messaggio.',
    'La mia casella è su Gmail: i messaggi sono conservati da Google, che può trattarli anche negli Stati Uniti. Lo permette l\'accordo tra Unione Europea e Stati Uniti «Data Privacy Framework», a cui Google aderisce (policies.google.com/privacy/frameworks). Non li do a nessun altro.',
    'Non mandarmi registrazioni o informazioni delicate, per esempio sulla salute. Se hai meno di 14 anni, fatti aiutare da un genitore.',
    '# Se la scarichi dal Play Store',
    'Google gestisce il download secondo le sue regole (policies.google.com/privacy). A me mostra numeri complessivi, recensioni pubbliche e, se in Android hai attivato l\'invio dei dati di diagnostica, segnalazioni di errore con dettagli tecnici del telefono ma senza il tuo nome. Li uso solo per migliorare l\'app, un altro mio legittimo interesse.',
    'Se provi l\'app come tester, inserisco il tuo indirizzo email nella Play Console di Google, che può trattarlo anche negli Stati Uniti (con la stessa garanzia delle email), solo per darti accesso: è un mio legittimo interesse. Lo tolgo quando la prova finisce o quando me lo chiedi. I commenti che mi mandi durante la prova li uso solo per migliorare l\'app.',
    '# I tuoi diritti',
    'Puoi chiedermi di vedere, correggere o cancellare i tuoi dati, oppure di conservarli senza usarli, scrivendo al contatto indicato sopra. Ti rispondo entro un mese.',
    'Puoi anche fare reclamo al Garante per la protezione dei dati personali (garanteprivacy.it) o all\'autorità del paese in cui vivi.',
    '# Puoi dire di no',
    '<strong>Puoi opporti in ogni momento all\'uso dei tuoi dati</strong>: scrivimelo, smetto di usarli e cancello quelli che ho io. La tua recensione puoi cancellarla tu dal Play Store; le statistiche le tiene Google.',
    '# Pagina web e modifiche',
    'Questa informativa è anche su una pagina web ospitata da GitHub, che per sicurezza registra l\'indirizzo IP di chi la visita (docs.github.com/site-policy/privacy-policies/github-general-privacy-statement). Se cambia qualcosa, aggiorno il testo e la data in alto.',
  ],
  'Copyright': [
    '© 2026 <strong>$author</strong>. Testi, grafica e codice originale di questa app: tutti i diritti riservati, salvo i componenti di terzi elencati qui sotto. Puoi usarla liberamente per studiare e insegnare.',
    '# Suoni e musica',
    'Negli esercizi tutti i suoni sono sintetizzati dal telefono: non ci sono registrazioni, campioni o brani protetti. Il breve esempio in «Canzone» è stato scritto per questa app. I ritmi tradizionali (clave, tresillo, bembé, bulería…) appartengono al patrimonio culturale comune.',
    '# Componenti di terzi',
    '- <strong>Inter</strong>, carattere tipografico: © The Inter Project Authors, SIL Open Font License 1.1.',
    '- <strong>Icone</strong>: basate su Feather Icons (© Cole Bemis), licenza MIT, e Material Icons (© Google), licenza Apache 2.0.',
    '- <strong>Voce delle Lezioni</strong>: è una voce sintetica, creata al computer con Supertonic 3 (© Supertone Inc., licenza OpenRAIL-M). Non è la registrazione di una persona. Testi, disegni e musiche dei video sono originali.',
    '- I testi completi, con le librerie del programma, sono in «Licenze».',
    '# Ispirazione',
    'L\'idea di mostrare i ritmi come poligoni e di accelerare un battito fino a farne una nota è ispirata a due video divulgativi delle pagine Facebook <strong>Rhythmicgeometry</strong> e <strong>The Lab</strong>. Questa app non è affiliata a loro e non contiene loro immagini, audio o codice: testi, disegni e suoni sono stati realizzati da zero.',
    '# Come è stata realizzata',
    'App ideata da $author e sviluppata con l\'aiuto di strumenti di intelligenza artificiale.',
    '# Ringraziamenti',
    'Un grazie speciale a <strong>Roberto Calzolari</strong>.',
    '# Segnalazioni',
    'Se ritieni che un contenuto violi un tuo diritto, scrivi a <strong>$contactEmail</strong>: verrà verificato e, se necessario, rimosso.',
  ],
};

const _mit =
    'Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:\n\nThe above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.\n\nTHE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.';

/// Aggiunge alle licenze delle librerie quelle dei materiali portati dal sito.
void registerLicenses() => LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks(['Inter'], await rootBundle.loadString('assets/licenses/inter-ofl.txt'));
      yield const LicenseEntryWithLineBreaks(['Feather Icons'], 'The MIT License (MIT)\n\nCopyright (c) 2013-2023 Cole Bemis\n\n$_mit');
      yield LicenseEntryWithLineBreaks(['Supertonic 3'], 'Model used to generate the synthetic voice of the lessons. © Supertone Inc.\nhttps://huggingface.co/Supertone/supertonic-3\n\n${await rootBundle.loadString('assets/licenses/supertonic-openrail.txt')}');
    });
