# Pubblicare su Google Play

Regole lette il 26 dicembre 2026. Prima di ogni invio conviene ricontrollare le pagine linkate: Google le cambia spesso.

## Solo il titolare dell'account

1. **Email.** Con l'account personale Google mostra a tutti nome legale, paese ed email dello sviluppatore. Si usa la casella dedicata `sitomusicale@gmail.com`. Se cambia, va cambiata anche in `lib/core/info.dart` (`contactEmail`), poi si rigenera `privacy.html`.
2. **Account Play Console.** 25 dollari una volta sola, 18 anni compiuti, verifica di identità e di un telefono Android vero. [Requisiti](https://support.google.com/googleplay/android-developer/answer/6112435)
3. **Chiave di caricamento.** Si crea una volta. Il comando chiede la password; il nome dentro la chiave è quello dell'app, senza dati personali:

   ```
   keytool -genkeypair -v -keystore ~/studio-musicale-upload.jks -alias upload -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Studio Musicale"
   ```

   Poi si crea `android/key.properties` (già escluso da git):

   ```
   storeFile=/percorso/completo/studio-musicale-upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```

   Due copie di chiave e password, in due posti diversi. Con la firma gestita da Google una chiave persa si può sostituire, ma serve una richiesta. [Firma](https://developer.android.com/studio/publish/app-signing)
4. **Pubblicare `privacy.html`** sul ramo `main`: l'indirizzo sarà `https://albigand.github.io/studio-musicale/privacy.html`.

## Creare il file da caricare

```
tool/dev.sh bundle --release
```

Il file è `build/app/outputs/bundle/release/app-release.aab`. Il comando si ferma se una libreria aggiunge il permesso Internet: l'informativa promette che non c'è. Ogni caricamento vuole un numero più alto dopo il `+` di `version` in `pubspec.yaml`.

## Test interno

Fino a 100 persone, invitate con l'indirizzo dell'account Google. Si può avviare prima di completare i moduli. [Test](https://support.google.com/googleplay/android-developer/answer/9845334)

Chi ha già installato l'APK a mano deve disinstallarlo, perché la firma è diversa. **I progressi si perdono**, a meno di copiare prima il salvataggio da Progressi e incollarlo nella nuova versione.

## Risposte per i moduli

| Modulo | Risposta |
|---|---|
| Norme sulla privacy | L'indirizzo di `privacy.html` |
| Accesso all'app | Tutto disponibile senza credenziali |
| Annunci | No |
| Sicurezza dei dati | Nessun dato raccolto, nessun dato condiviso. Audio e progressi restano sul telefono; le email partono dal programma di posta di chi scrive |
| Pubblico di destinazione | 13-15, 16-17, 18+. Le regole per le famiglie valgono con fasce più basse, e anche con 13-15 nei paesi dove a quell'età si è considerati bambini |
| Classificazione dei contenuti | Nessuna violenza, linguaggio, acquisti o contatti fra utenti |
| Servizio in primo piano | `mediaPlayback`, vedi sotto |
| Stato di commerciante (DSA) | La scelta è del titolare. Un'app gratuita, senza annunci né acquisti e fatta per passione, di norma non è commerciale. Account nuovi: si dichiara alla creazione; già esistenti: entro il 1° febbraio 2027 |

**Servizio in primo piano, testo da incollare**

> The metronome keeps playing when the screen is off or the app is in the background, so musicians can practise without looking at the phone. The user starts it with the Start button. A notification with a Stop button is shown while it plays. If the system stopped or delayed it, the beat would break and the metronome would be useless.

Serve anche un video breve: apri Metronomo, premi Inizia, spegni lo schermo, il suono continua, premi Ferma nella notifica. [Dichiarazione](https://support.google.com/googleplay/android-developer/answer/13392821)

## Prima della pubblicazione vera

Gli account personali creati dopo il 13 novembre 2023 devono fare un test chiuso con almeno 12 persone iscritte per 14 giorni di fila. Il test interno non conta. [Regola](https://support.google.com/googleplay/android-developer/answer/14151465)

## Impegni presi con l'informativa

- Cancellare le email entro 12 mesi dall'ultimo messaggio, anche da Posta inviata e Cestino. Serve un promemoria.
- Smettere di usare i dati di chi si oppone, e cancellarli.
- Rispondere entro un mese a chi chiede dei propri dati.
- Togliere gli indirizzi dei tester quando la prova finisce.
- Se l'app cambia (Internet, statistiche, account), prima si aggiorna l'informativa.
