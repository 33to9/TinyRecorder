<p align="center">
<img src="../img/tinyrecorder-header.png" alt="TinyRecorder" width="800">
</p>
<h3 align="center">Registratore di schermo e audio di sistema gratuito, leggero e open source per macOS (12.3–27)</h3>
<p align="center">
<a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/v/release/33to9/TinyRecorder?style=flat" alt="Latest release"></a> <a href="https://github.com/33to9/TinyRecorder/releases"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/total?style=flat" alt="Total downloads"></a> <a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/latest/total?style=flat" alt="Downloads of the latest release"></a> <a href="https://github.com/33to9/TinyRecorder/blob/main/LICENSE"><img src="https://img.shields.io/github/license/33to9/TinyRecorder?style=flat" alt="License"></a> <a href="https://buymeacoffee.com/tinyrecorder"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=flat&logo=buy-me-a-coffee&logoColor=black" alt="Buy Me a Coffee"></a>
</p>
<p align="center">
<a href="https://www.tinyrecorder.app/it/"><b>Sito web: www.tinyrecorder.app</b></a> · <a href="https://x.com/TinyRecorderapp"><b>X: @TinyRecorderapp</b></a> · <a href="https://www.tinyrecorder.app/it/#video"><b>▶ Video introduttivo (in inglese)</b></a>
</p>
<p align="center">
<a href="../README.md">English</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <b>Italiano</b> · <a href="README.ja.md">日本語</a> · <a href="README.de.md">Deutsch</a> · <a href="README.es.md">Español</a>
</p>

> **TinyRecorder** è un registratore dello schermo nativo, gratuito e open source (~3,3 MB di download) per macOS basato su ScreenCaptureKit, pensato per demo quotidiane, riunioni, lezioni e interviste — con audio di sistema interno (senza BlackHole), registrazione solo audio, indicatori di livello microfono in tempo reale, guadagno 200% e fallback automatico in caso di disconnessione, anteprima fluttuante per trascinare e condividere, esportazione GIF integrata, compressione in un clic sotto i `<10 MB`, scudo privacy, registrazione anti-crash in segmenti da 10 secondi, tracce audio separate per editor video, oltre a CLI, link opzionali `tinyrecorder://`, azioni post-registrazione (Comandi Rapidi/script) e AppleScript per launcher e agenti IA. Nessun bot in chiamata, nessun account, nessuna filigrana, nessuna pubblicità.


https://github.com/user-attachments/assets/bf8c2512-a823-40e2-bb89-748e7202bd74

## Punti di forza

- **Audio di sistema nativo e microfono affidabile**: Registra subito l'audio del Mac e il microfono su macOS 13+ senza BlackHole, oppure solo audio in AAC, MP3, Opus, ALAC o FLAC. Controlla il livello del microfono prima di iniziare e nella barra dei menu per non registrare mai a vuoto, amplifica le voci basse fino al 200% con limitazione morbida e continua senza interruzioni passando al microfono predefinito se uno esterno si scollega. Per impostazione predefinita le tracce sono unite per la riproduzione diretta; disattiva **Preferenze → Output → «Mixa tutte le tracce audio»** per salvare tracce separate per Final Cut Pro, Premiere, DaVinci Resolve o CapCut.
- **Registrazione locale di riunioni, lezioni e interviste**: Registra l'app della riunione, la sua finestra o solo l'audio (AAC, MP3, Opus, ALAC o FLAC) con tracce separate per microfono e audio di sistema, scudo privacy per notifiche e app scelte, segmenti anti-crash da 10 secondi per chiamate lunghe e azioni post-registrazione (Comandi Rapidi/script) per caricare o trascrivere automaticamente. Nessun bot entra nella chiamata e nulla viene caricato nel cloud: la registrazione resta un file sul tuo Mac.
- **Trascina per condividere, GIF integrata e MP4 compatto**: Trascina le registrazioni dall'anteprima fluttuante direttamente in Slack, GitHub, Finder o nel tuo editor video — esporta GIF animate senza app aggiuntive o comprimi sotto i 10 MB in un clic lasciando intatto il file originale.
- **Scudo privacy**: Escludi automaticamente le app sensibili (anche se aperte durante la registrazione), i banner delle notifiche di sistema (e i widget da macOS 14), i file sulla scrivania, le icone del Centro di controllo e TinyRecorder stesso.
- **Anti-crash e pronto per il montaggio**: Scrive MP4/MOV frammentati ogni 10 secondi con controllo dello spazio su disco così un blocco o un blackout non rovina mai la ripresa, con supporto H.265, H.264, HDR (macOS 15+) e canale alfa.
- **Launcher, azioni post-registrazione e agenti IA**: Avvia e copia registrazioni in un clic da Raycast, Alfred, Comandi Rapidi o Stream Deck tramite link opzionali `tinyrecorder://` (`tinyrecorder://toggle-copy`), esegui automaticamente un comando rapido di macOS o uno script personalizzato dopo ogni salvataggio (caricamento, trascrizione, archiviazione), oppure usa la CLI `tinyrecorder` (`skill`, `completion zsh|bash`, `frames --sheet`) e AppleScript con Claude Code o Codex.
- **Leggero, nativo e pensato per demo e riunioni quotidiane (macOS 12.3–27)**: Download universale da ~3,3 MB per Apple Silicon e Intel: ricorda l'ultimo schermo esterno e l'area per schermo, ridimensiona le finestre a 1080p / 720p in un clic, registra iPhone/iPad via USB ed è mantenuta attivamente per macOS 27 («Golden Gate»).

## Cosa registra

- Lo schermo intero (ricorda l'ultimo schermo), un'area selezionata (memorizzata per schermo), una o più finestre (con preset 1280×720 / 1440×900 / 1600×900 / 1920×1080 / 800×600) oppure una singola app
- Solo l'audio di sistema, con o senza il microfono
- **Un iPhone o iPad collegato**: vedi sotto
- Sovrapposizione fotocamera e Sovrapposizione relatore (macOS 14 e versioni successive) durante la registrazione
- Controllo della registrazione dalla barra dei menu, dal menu **Registrazione** (`⌘.` per interrompere), dal menu del Dock o dal pannello di controllo mobile

### Registrare un iPhone / iPad

TinyRecorder può registrare lo schermo di un iPhone o iPad collegato al tuo Mac. Funziona sul Mac: non è un'app per iOS.

1. Collega il dispositivo con un cavo USB, sbloccalo e tocca **Autorizza** se richiesto.
2. Nella barra strumenti di registrazione di TinyRecorder, fai clic su **Dispositivo mobile**. Vengono elencati i dispositivi collegati.
3. Se serve, attiva **Muto** e scegli una **Preimpostazione** (qualità), poi fai clic sul nome del dispositivo per avviare la registrazione.

macOS vede il dispositivo come una fotocamera esterna, quindi serve il permesso **Fotocamera** (non Registrazione schermo). Se non compare alcun dispositivo, ricollega il cavo e verifica che il dispositivo sia sbloccato.

## Requisiti di sistema

- macOS 12.3 o versioni successive

## Installazione

### Opzione 1: installazione con un comando (consigliata, nessun avviso di Gatekeeper)

Apri Terminale, incolla questo comando e premi Invio:

```bash
curl -fsSL https://dl.tinyrecorder.app/install.sh | bash
```

Lo script scarica direttamente l'ultima versione (senza account GitHub, con fallback automatico su GitHub), ne verifica lo SHA-256 e la firma del codice, la installa in Applicazioni e la apre. I file scaricati con curl non hanno l'attributo di quarantena, quindi macOS non blocca il primo avvio. Lo script è breve: se vuoi, [leggilo](../install.sh) prima.

### Opzione 2: Homebrew

```bash
brew install --cask 33to9/tap/tinyrecorder
```

Se hai aggiunto il tap separatamente con `brew tap 33to9/tap`, Homebrew 7 e successivi leggono i suoi cask solo dopo `brew trust 33to9/tap`. Il comando qui sopra lo fa per te.

### Opzione 3: DMG

Scarica l'ultimo `TinyRecorder_vX.Y.Z.dmg` direttamente da [tinyrecorder.app](https://www.tinyrecorder.app/it/download) (senza account GitHub) o da [GitHub Releases](https://github.com/33to9/TinyRecorder/releases/latest), aprilo e trascina TinyRecorder nella cartella Applicazioni.

L'app non è autenticata da Apple, quindi macOS ne blocca il primo avvio una sola volta:
- **macOS 15 e versioni successive**: fai doppio clic sull'app (compare un avviso), poi apri **Impostazioni di Sistema → Privacy e sicurezza**, scorri verso il basso e fai clic su **Apri comunque**
- **macOS 12–14**: fai clic destro sull'app → **Apri**

### Aggiornamenti

Usa **Verifica aggiornamenti…** nell'app: non devi scaricare nulla, non compare alcun avviso di Gatekeeper e i permessi vengono mantenuti.

## Permessi necessari

| Permesso | Serve per |
|---|---|
| Registrazione schermo | Registrare schermo / finestra / app / audio di sistema |
| Microfono | Registrare la tua voce |
| Fotocamera | Sovrapposizione fotocamera / Sovrapposizione relatore / registrazione di iPhone o iPad |
| Accessibilità (facoltativo) | Necessario solo se usi i formati predefiniti di ridimensionamento finestra (es. 720p / 1080p) nel selettore finestre |

### Configurazione al primo avvio

Al primo avvio si apre una breve guida passo passo:

1. **Registrazione schermo**: fai clic su **Concedi permesso**, poi attiva **TinyRecorder** in **Impostazioni di Sistema → Privacy e sicurezza → Registrazione schermo e audio di sistema**. Quando la guida mostra un segno di spunta verde, TinyRecorder si riavvia automaticamente dopo 3 secondi (oppure puoi riavviarlo subito).
2. **Microfono** (facoltativo): se commenti a voce, consentilo subito, così la prima registrazione non verrà interrotta da una richiesta di sistema.
3. **Formato predefinito**: H.265 / H.264 e MP4 / MOV, modificabile in seguito in Preferenze.
4. **Inizia**: mostra da dove si avvia la registrazione (icona nella barra dei menu / Dock) e apre la barra strumenti di registrazione.

### La guida ai permessi continua a comparire dopo un aggiornamento

Dalla versione 1.7.15 l'app è firmata con un certificato fisso, quindi gli aggiornamenti dall'app mantengono il permesso. Di norma lo vedrai solo aggiornando da una versione precedente.

Se l'interruttore di TinyRecorder è già attivo, non resta attivo, oppure ogni pulsante apre ancora la guida ai permessi, il permesso registrato in macOS appartiene a una build precedente (macOS associa il permesso alla firma del codice dell'app, e quella firma è cambiata). Puoi risolvere in uno di questi modi:

- Nella guida ai permessi, fai clic su **Reimposta permesso e riavvia**, poi concedi di nuovo il permesso; oppure
- **Preferenze → Generali → Permessi → Permesso di registrazione schermo → Ripara…**; oppure
- Chiudi TinyRecorder, esegui `tccutil reset ScreenCapture com.33to9.TinyRecorder` in Terminale, riapri TinyRecorder e concedi di nuovo il permesso.

## Privacy

Le registrazioni non lasciano mai il tuo Mac. Per migliorare l'app, TinyRecorder invia statistiche d'uso anonime tramite [TelemetryDeck](https://telemetrydeck.com/privacy/): la versione dell'app e di macOS, la lingua, il modello di Mac e, per ogni registrazione, il tipo (schermo, finestra, area, audio e così via), il formato, il codificatore, la frequenza dei fotogrammi, se il microfono era attivo e il relativo guadagno, se l'opzione per nascondere le notifiche di sistema era attiva, la durata, se è stata salvata e, in caso di errore, un codice di errore. Ogni registrazione riceve un proprio ID casuale per collegare questi dati; non è legato a te né al file. Anche l'apertura di un selettore di registrazione, la scelta di una destinazione o la chiusura senza avviare vengono registrate con un proprio ID casuale, e se l'app si chiude o si arresta in modo anomalo durante la registrazione o il salvataggio, all'avvio successivo viene segnalato il tentativo non completato (usando solo quell'ID casuale, il tipo, l'origine e l'ultima fase). Indica inoltre quali passaggi della configurazione iniziale hai raggiunto o saltato, se l'accesso alla registrazione dello schermo e al microfono è stato richiesto e concesso, quale azione dell'anteprima fluttuante hai usato (come trascina, copia, ritaglia o condividi, insieme al tipo di file), l'esito delle esportazioni integrate in GIF o MP4 compatto (durata, fascia del rapporto di dimensione oppure motivo e codice di errore in caso di errore), l'eventuale passaggio al microfono predefinito se uno esterno si scollega, il preset di ridimensionamento finestra usato e l'esito di eventuali comandi rapidi o script eseguiti dopo la registrazione. Per ogni registrazione indica anche da dove l'hai avviata (barra degli strumenti, barra dei menu, scorciatoia, script, link URL o riga di comando) e se era la prima. Non invia mai le registrazioni, i nomi dei file, le cartelle, i titoli di finestre o app né i messaggi di errore. Non ci sono account né ID utente: l'app crea un identificatore casuale che viene sottoposto a hash prima dell'invio, e TelemetryDeck non memorizza gli indirizzi IP. Per disattivarle, apri Preferenze › Generali › Privacy e disattiva «Condividi dati di utilizzo anonimi».

Le statistiche d'uso sono attive per impostazione predefinita. Tutti i dettagli: [pagina sulla privacy](https://www.tinyrecorder.app/it/privacy).

## Strumento da riga di comando

TinyRecorder include il comando `tinyrecorder`. Homebrew lo configura quando installa l'app, e il programma di installazione su una riga lo collega se non serve la password. Altrimenti scegli **TinyRecorder › Installa strumento da riga di comando…** (anche in Preferenze › Generali, dalla versione 1.8.22) oppure esegui una volta:

```bash
sudo mkdir -p /usr/local/bin && sudo ln -sfn /Applications/TinyRecorder.app/Contents/Resources/tinyrecorder /usr/local/bin/tinyrecorder
```

Poi, per esempio:

```bash
tinyrecorder record screen 1 --duration 10
tinyrecorder list windows --app TextEdit          # ID, titoli e dimensioni delle finestre
tinyrecorder record window --id 1234 --output ~/Desktop/demo.mp4
tinyrecorder status
tinyrecorder stop
tinyrecorder record area 0,0,1280,720 --duration 5 --quiet
tinyrecorder frames ~/Desktop/demo.mp4 --sheet    # un'immagine che mostra cosa è stato registrato
tinyrecorder screenshot window --id 1234 --output shot.png
tinyrecorder doctor                               # controlla i permessi e la cartella di salvataggio
```

`record` attende che la registrazione sia davvero iniziata, `stop` attende che il file sia salvato e ne stampa il percorso, e con `--json` i comandi stampano JSON (un oggetto JSON, o un array JSON per `list`).

- `list displays`, `list windows` e `list apps` mostrano cosa si può registrare, con i numeri degli schermi e gli ID delle finestre.
- `record area X,Y,WIDTH,HEIGHT` registra un'area indicata in punti dall'angolo superiore sinistro dello schermo (`--display N` per un altro schermo), senza trascinare.
- `screenshot` salva un PNG (o JPEG se `--output` termina con `.jpg`/`.jpeg`) di uno schermo, di una finestra o di un'area e ne stampa il percorso. Usa il permesso di registrazione schermo di TinyRecorder, quindi il terminale non ne ha bisogno (macOS 14 o successivo).
- `--output PATH` salva la registrazione con quel nome. `config --format mp4|mov --codec h264|h265` imposta il formato del file e il codec.
- `--quiet` parte subito e dopo non mostra l'anteprima, così niente intralcia la registrazione o lo screenshot successivo (`--no-countdown` e `--no-preview` fanno solo una delle due cose).
- `frames FILE` salva immagini fisse da una registrazione (`--every 2`, `--count 8`, o `--sheet` per un unico provino con i tempi), così un agente può controllare cosa ha registrato senza riprodurre il video.
- `doctor` controlla che ci sia tutto il necessario: il permesso di registrazione schermo, il permesso di controllare TinyRecorder, il comando nel PATH e la cartella di salvataggio. `config --show` stampa le impostazioni attuali.
- `skill` stampa una guida pronta per gli agenti di programmazione IA (`--json` la restituisce in JSON). `completion zsh` e `completion bash` stampano gli script di completamento per la shell.

Esegui `tinyrecorder help` per vedere tutti i comandi e le opzioni. `list`, `screenshot`, `record area X,Y,WIDTH,HEIGHT`, `--id`, `--output`, `--format` e `--codec` richiedono la versione 1.8.25 o successiva; `doctor`, `frames`, `config --show`, `--quiet`, `--no-countdown` e `--no-preview` richiedono la 1.8.26 o successiva; `skill` e `completion` richiedono la 1.8.57 o successiva.

### Uso con gli agenti IA

Gli agenti di programmazione come Claude Code, Codex o Cursor eseguono comandi da terminale, quindi possono registrare lo schermo con `tinyrecorder`: per esempio un bug che riproducono o una demo di una funzione appena creata. Esegui `tinyrecorder skill` per stampare la guida aggiornata, oppure aggiungi questo al `CLAUDE.md` o all'`AGENTS.md` del progetto:

```markdown
## Registrazione dello schermo
TinyRecorder è installato. Usa il comando `tinyrecorder` per registrare lo schermo:
- Se un comando non riesce, esegui `tinyrecorder doctor` e dimmi cosa riporta.
- `tinyrecorder record screen 1 --duration 15 --quiet --json` registra lo schermo principale per 15 secondi e stampa {"file": "<PERCORSO>"}.
- `tinyrecorder frames <PERCORSO> --sheet --json` salva un'immagine con i fotogrammi della registrazione; guardala per controllare cosa è stato registrato.
- `tinyrecorder list windows --json` elenca le finestre con i loro ID; `tinyrecorder record window --id <ID>` avvia la registrazione di una finestra, e `tinyrecorder stop --json` la interrompe e stampa il file.
- `tinyrecorder screenshot window --id <ID> --json` (o `screenshot screen 1`) salva un PNG e stampa {"file": "<PERCORSO>"}.
- `--output <PERCORSO>` su `record` sceglie dove salvare la registrazione.
- `tinyrecorder status --json` indica se è in corso una registrazione.
Gli errori vanno su stderr con uno stato di uscita diverso da 0. Esegui `tinyrecorder help` per tutte le opzioni.
```

macOS chiede comunque una volta il permesso di registrazione dello schermo e quello di controllare TinyRecorder dal terminale, e la barra dei menu mostra quando è in corso una registrazione, quindi nulla viene registrato senza che tu lo veda.

## Schema URL

Per Raycast, Alfred, Comandi Rapidi e Stream Deck, TinyRecorder supporta anche i link `tinyrecorder://` (versione 1.8.57 o successiva). Attiva prima **Consenti automazione tramite schema URL** in **Preferenze → Generali** (disattivato per impostazione predefinita affinché i link web non possano avviare registrazioni).

- `tinyrecorder://toggle` — avvia la registrazione dell'ultimo schermo usato (o di quello attivo), oppure ferma la registrazione corrente
- `tinyrecorder://toggle-copy` — avvia o ferma la registrazione e copia il file salvato negli appunti
- `tinyrecorder://record/screen`, `record/area`, `record/window`, `record/app`, `record/audio` — avvia una registrazione o apre un selettore (`?display=N` per `screen`/`toggle`, `?copy=1` e `?quiet=1` per `screen`/`area`/`audio`/`toggle`)
- `tinyrecorder://stop`, `pause`, `resume`, `mute`, `discard`, `open-folder` — controlla una registrazione attiva o apre la cartella di salvataggio

## Azioni dopo la registrazione

In **Preferenze → Registrazione → Dopo la registrazione** (versione 1.8.57 o successiva), puoi eseguire facoltativamente un **comando rapido di macOS** o uno **script personalizzato** eseguibile in background ogni volta che una registrazione viene salvata (saltato per registrazioni `--quiet` / `?quiet=1`). TinyRecorder passa il percorso del file salvato come input del comando rapido oppure come `$1` e `TINYRECORDER_FILE` (insieme a `TINYRECORDER_TYPE`).

## Automazione (AppleScript)

TinyRecorder si può controllare con AppleScript: puoi avviare e fermare le registrazioni dal Terminale, dall'app Comandi Rapidi (azione **Esegui AppleScript**), da Raycast, Alfred, Keyboard Maestro o dai tuoi script.

Dal Terminale:

```bash
osascript -e 'tell application "TinyRecorder" to record screen numbered 1'
osascript -e 'tell application "TinyRecorder" to stop recording'
```

La prima volta macOS chiede se l'app che esegue lo script (per esempio Terminale) può controllare TinyRecorder. Fai clic su **OK**. Puoi cambiarlo in seguito in **Impostazioni di Sistema → Privacy e sicurezza → Automazione**.

| Comando | Cosa fa |
|---|---|
| `record screen numbered 1` | Registra lo schermo 1 (la numerazione parte da 1). Senza `numbered` apre la scelta dello schermo |
| `record application named "Safari"` | Registra un'app indicandone il nome. Senza `named` apre la scelta dell'app |
| `record window titled "Titolo" in application "Safari"` | Registra una finestra indicandone il titolo esatto; `in application` è facoltativo. Senza `titled` apre la scelta della finestra |
| `record window identified by 1234` | Registra la finestra con questo ID (vedi `list targets`) |
| `record screen area` | Apre la selezione dell'area; trascini l'area con il mouse |
| `record screen area rectangle "0,0,1280,720"` | Registra quest'area: x, y, larghezza e altezza in punti dall'angolo superiore sinistro dello schermo. Aggiungi `display number 2` per un altro schermo |
| `record system audio` | Registra solo l'audio di sistema. Aggiungi `microphone true` per includere il microfono in questa registrazione |
| `pause recording` / `resume recording` | Mette in pausa / riprende la registrazione |
| `stop recording` | Ferma e salva la registrazione |
| `stop recording with waiting until saved` | Interrompe la registrazione, attende che il file sia salvato (incluso il missaggio o la conversione dell'audio) e ne restituisce il percorso. Se il salvataggio non riesce, restituisce un errore. |
| `recording status` | Restituisce lo stato (idle, countdown, starting, recording o paused) e, durante la registrazione, il tipo e i secondi registrati. |
| `discard recording` | Ferma la registrazione ed elimina definitivamente il file non salvato |
| `list targets showing "windows"` | Elenca le finestre registrabili con i loro ID, una per riga. Anche `"displays"` e `"apps"`; aggiungi `in application "Safari"` per restringere l'elenco, o `json true` per avere JSON |
| `diagnose` | Controlla i permessi di registrazione schermo e microfono e la cartella di salvataggio, ed elenca le impostazioni: una riga per voce (tipo, stato, nome, valore), o JSON con `json true` |
| `extract frames from file "/path/demo.mp4"` | Salva immagini fisse da una registrazione e ne restituisce i percorsi. Aggiungi `interval 2`, `frame count 8`, `contact sheet true`, `maximum width 640` o `saving to "/folder"` |
| `take screenshot` | Salva un PNG dello schermo 1 e ne restituisce il percorso (macOS 14 o successivo). Aggiungi `display number 2`, `window identified by 1234`, `window titled "Titolo"` o `rectangle "x,y,w,h"`, e `saving to "~/shot.png"` |
| `configure …` | Modifica le impostazioni di registrazione (vedi sotto) |

`configure` accetta uno qualsiasi di questi parametri. Le modifiche vengono salvate, come se le cambiassi nelle Preferenze, e il comando non si può usare durante una registrazione.

| Parametro | Valore |
|---|---|
| `fps` | 10, 15, 24, 30, 60, 90, 120, 144 o 240 |
| `quality` | 1 = bassa, 2 = media, 3 = alta |
| `hires` | `true` registra in risoluzione Retina |
| `cursor` | Registra il puntatore del mouse |
| `sound` | Registra l'audio di sistema / delle app |
| `microphone` | Registra il microfono |
| `mic device` | Nome del dispositivo di ingresso, oppure `"default"` |
| `hdr` | Registra in HDR (macOS 15 e successivi) |
| `save folder` | Cartella in cui salvare le registrazioni; deve esistere, `~` è consentito |
| `file format` | `"mp4"` o `"mov"` |
| `video codec` | `"h264"` o `"h265"` |
| `countdown` | Ritardo prima della registrazione, in secondi (da 0 a 99) |
| `show preview` | Mostra la miniatura di anteprima dopo il salvataggio |

Esempio: registra lo schermo 1 per un minuto.

```applescript
tell application "TinyRecorder"
    configure fps 30 quality 2 cursor true save folder "~/Movies"
    record screen numbered 1
end tell
delay 60
tell application "TinyRecorder" to stop recording
```

Da sapere:
- I comandi di registrazione ritornano subito. Se è impostato **Ritardo prima della registrazione** (Preferenze → Registrazione), la registrazione parte dopo il conto alla rovescia: aggiungi quel tempo a `delay`.
- Durante il conto alla rovescia, `stop recording` o `discard recording` annullano la registrazione prima che inizi; un altro comando di registrazione viene rifiutato come se fosse già in corso.
- Ogni comando di registrazione (tranne quelli che aprono una scelta) accetta `showing preview false` per non mostrare anteprima, rifinitore né notifica al termine e `countdown 0` per partire subito, solo per quella registrazione.
- Ogni comando di registrazione (tranne quelli che aprono una scelta) accetta `saving to "/path/name"`: la registrazione viene salvata lì, con l'estensione del formato attuale. La cartella deve esistere e un file esistente non viene mai sostituito.
- Se un titolo corrisponde a più finestre, il comando restituisce un errore; usa invece l'ID della finestra. Se un'app ha finestre su più schermi, TinyRecorder apre la scelta per farti selezionare manualmente, e il comando restituisce un errore.
- Gli errori (registrazione già in corso, nessuna registrazione attiva, permesso di registrazione schermo mancante) vengono restituiti allo script, quindi `osascript` termina con un errore. Lo stesso vale per un numero di schermo non valido o un'app o finestra non trovata; non compare alcuna finestra di dialogo.
- `pause`, `resume` e `discard` non funzionano per le registrazioni di iPhone / iPad; `stop recording` sì.

## Compilazione dal codice sorgente

Requisiti: Xcode 15 o versioni successive con l'SDK di macOS.

```bash
git clone https://github.com/33to9/TinyRecorder.git
cd TinyRecorder
open TinyRecorder.xcodeproj
# Seleziona lo schema TinyRecorder, poi compila (⌘B / ⌘R)
```

La CI compila tramite GitHub Actions (`.github/workflows/build.yml`): fai il push di un tag `v*` per pubblicare una release.

## Sostieni TinyRecorder

TinyRecorder è 100% gratuito e open source: nessun account, nessuna filigrana, nessuna pubblicità. Se ti è utile, puoi [offrirmi un caffè](https://buymeacoffee.com/tinyrecorder) per aiutare a coprire la quota annuale di notarizzazione Apple ($99/anno) e la manutenzione continua per le nuove versioni di macOS.

Per segnalare bug o richiedere funzionalità apri una segnalazione su [GitHub Issues](https://github.com/33to9/TinyRecorder/issues). Per richieste su privacy, sicurezza, stampa o contatti senza account GitHub, scrivi a [hi@tinyrecorder.app](mailto:hi@tinyrecorder.app).

## Licenza e riconoscimenti

Questo progetto è distribuito con licenza **AGPL-3.0** (vedi [LICENSE](../LICENSE)).

TinyRecorder è la continuazione mantenuta dalla community di [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) di [lihaoyun6](https://github.com/lihaoyun6) (il cui sviluppo si è fermato a metà 2025), e include i fix per i controlli della barra dei menu su macOS 27 (segnalazioni originali [#295](https://github.com/lihaoyun6/QuickRecorder/issues/295) / [#296](https://github.com/lihaoyun6/QuickRecorder/issues/296)) oltre ad aggiornamenti continui di funzionalità e compatibilità.

- Progetto originale: [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) — Copyright © 2024 [lihaoyun6](https://github.com/lihaoyun6)
- Motore di registrazione dello schermo derivato in parte da [Azayaka](https://github.com/Mnpn/Azayaka) di @Mnpn
- Curato da [33to9](https://github.com/33to9) — Copyright © 2026–2027
