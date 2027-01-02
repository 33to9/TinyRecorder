<p align="center">
<img src="../img/tinyrecorder-header.png" alt="TinyRecorder" width="800">
</p>
<h3 align="center">Kostenloser, schlanker Open-Source-Bildschirm- und Systemaudio-Rekorder für macOS (12.3–27)</h3>
<p align="center">
<a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/v/release/33to9/TinyRecorder?style=flat" alt="Latest release"></a> <a href="https://github.com/33to9/TinyRecorder/releases"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/total?style=flat" alt="Total downloads"></a> <a href="https://github.com/33to9/TinyRecorder/releases/latest"><img src="https://img.shields.io/github/downloads/33to9/TinyRecorder/latest/total?style=flat" alt="Downloads of the latest release"></a> <a href="https://github.com/33to9/TinyRecorder/blob/main/LICENSE"><img src="https://img.shields.io/github/license/33to9/TinyRecorder?style=flat" alt="License"></a> <a href="https://buymeacoffee.com/tinyrecorder"><img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=flat&logo=buy-me-a-coffee&logoColor=black" alt="Buy Me a Coffee"></a>
</p>
<p align="center">
<a href="https://www.tinyrecorder.app/de/"><b>Website: www.tinyrecorder.app</b></a> · <a href="https://x.com/TinyRecorderapp"><b>X: @TinyRecorderapp</b></a> · <a href="https://www.tinyrecorder.app/de/#video"><b>▶ Schnellstart-Video (Englisch)</b></a>
</p>
<p align="center">
<a href="../README.md">English</a> · <a href="README.zh-Hans.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.it.md">Italiano</a> · <a href="README.ja.md">日本語</a> · <b>Deutsch</b> · <a href="README.es.md">Español</a>
</p>

> **TinyRecorder** ist ein kostenloser, schlanker Open-Source-Bildschirmrekorder (~3,3 MB Download) auf Basis von ScreenCaptureKit für macOS — gemacht für tägliche Demos, Meetings, Vorlesungen und Interviews: mit nativem Systemaudio (ohne BlackHole), Nur-Audio-Aufnahme, Live-Mikrofonpegel, bis zu 200 % Verstärkung & automatischem Mikrofon-Fallback, Drag-to-Share-Vorschau, integriertem GIF-Export, Ein-Klick-Komprimierung unter `<10 MB`, Privatsphäre-Schutz, absturzsicheren 10-Sekunden-Segmenten, getrennten Tonspuren für Schnittprogramme sowie CLI, optionalem `tinyrecorder://`-URL-Schema, Aktionen nach der Aufnahme (Kurzbefehle/Skripte) und AppleScript für Launcher und KI-Agenten. Kein Bot im Gespräch, kein Konto, kein Wasserzeichen, keine Werbung.


https://github.com/user-attachments/assets/bf8c2512-a823-40e2-bb89-748e7202bd74

## Highlights

- **Natives Systemaudio & ausfallsicheres Mikrofon**: Nimm Mac-Ton und Mikrofon ab macOS 13 sofort ohne BlackHole auf — oder reines Audio als AAC, MP3, Opus, ALAC oder FLAC. Live-Mikrofonpegel vorab und in der Menüleiste verhindern stumme Aufnahmen, bis zu 200 % Verstärkung mit Soft-Limiter hebt leise Stimmen an, und wird ein externes Mikrofon getrennt, wechselt die Aufnahme nahtlos auf das Standardmikrofon. Standardmäßig werden beide Spuren für die direkte Wiedergabe gemischt; deaktiviere **Einstellungen → Ausgabe → „Mikrofon in Hauptspur aufnehmen“** für getrennte Spuren in Final Cut Pro, Premiere, DaVinci Resolve oder CapCut.
- **Meetings, Vorlesungen & Interviews lokal aufnehmen**: Nimm die Meeting-App, ihr Fenster oder nur Audio (AAC, MP3, Opus, ALAC oder FLAC) auf — mit getrennten Mikrofon- und Systemaudio-Spuren, Privatsphäre-Schutz gegen Mitteilungen und gewählte Apps, absturzsicheren 10-Sekunden-Segmenten für lange Gespräche sowie Aktionen nach der Aufnahme (Kurzbefehle/Skripte) zum automatischen Hochladen oder Transkribieren. Kein Bot tritt deinem Gespräch bei und nichts wird hochgeladen — die Aufnahme bleibt eine Datei auf deinem Mac.
- **Drag-to-Share, integriertes GIF & kompaktes MP4**: Ziehe fertige Clips direkt aus der nicht-fokussierenden Vorschau in Slack, GitHub, Finder oder dein Schnittprogramm — exportiere GIFs ohne Zusatz-App oder komprimiere mit einem Klick unter 10 MB, während das Original unangetastet bleibt.
- **Privatsphäre-Schutz**: Schließe sensible Apps (auch wenn sie erst während der Aufnahme gestartet werden), Systemmitteilungen (ab macOS 14 inkl. Schreibtisch-Widgets), Schreibtischdateien, Kontrollzentrum-Symbole und TinyRecorder selbst automatisch aus.
- **Absturzsicher & schnittfreundlich**: Schreibt fragmentierte MP4/MOV-Dateien in 10-Sekunden-Segmenten mit Speicherplatz-Überwachung, damit Abstürze oder Stromausfälle keine Aufnahme zerstören — inklusive H.265, H.264, HDR (macOS 15+) und Alpha-Kanal.
- **Launcher, Aktionen nach der Aufnahme & KI-Agenten**: Starte und kopiere Aufnahmen mit einem Klick aus Raycast, Alfred, Kurzbefehlen oder Stream Deck per optionalem `tinyrecorder://`-Link (`tinyrecorder://toggle-copy`), starte nach jedem Speichern automatisch einen macOS-Kurzbefehl oder ein eigenes Skript (Upload, Transkription, Ablage) oder nutze die `tinyrecorder`-CLI (`skill`, `completion zsh|bash`, `frames --sheet`) und AppleScript mit Claude Code oder Codex.
- **Schlank, nativ & gemacht für tägliche Demos und Meetings (macOS 12.3–27)**: Nur ca. 3,3 MB als Universal-Download für Apple Silicon und Intel — merkt sich den zuletzt genutzten Bildschirm und Bereich, bringt App-Fenster per Klick auf 1080p / 720p, nimmt iPhones/iPads über USB auf und wird aktiv für macOS 27 („Golden Gate“) gepflegt.

## Was die App aufnimmt

- Den ganzen Bildschirm (merkt sich das letzte Display), einen ausgewählten Bereich (pro Display gespeichert), ein oder mehrere Fenster (inkl. 1280×720 / 1440×900 / 1600×900 / 1920×1080 / 800×600 Größen-Presets) oder eine einzelne App
- Nur das Systemaudio, mit oder ohne Mikrofon
- **Ein angeschlossenes iPhone oder iPad** – siehe unten
- Kameraeinblendung und Moderatorüberlagerung (ab macOS 14) während der Aufnahme
- Steuerung über die Menüleiste, das Menü **Aufnahme** (`⌘.` zum Stoppen), das Dock-Kontextmenü oder die schwebende Aufnahmesteuerung

### iPhone / iPad aufnehmen

TinyRecorder kann den Bildschirm eines iPhone oder iPad aufnehmen, das an deinen Mac angeschlossen ist. Die App läuft auf dem Mac; es ist keine iOS-App.

1. Schließe das Gerät per USB-Kabel an, entsperre es und tippe auf **Vertrauen**, falls du gefragt wirst.
2. Klicke in der Aufnahme-Symbolleiste von TinyRecorder auf **Mobilgerät**. Die angeschlossenen Geräte werden aufgelistet.
3. Aktiviere bei Bedarf **Stumm** und wähle eine **Voreinstellung** (Qualität), klicke dann auf den Gerätenamen, um die Aufnahme zu starten.

Für macOS erscheint das Gerät als externe Kamera, daher wird die Berechtigung für die **Kamera** benötigt (nicht für die Bildschirmaufnahme). Wird kein Gerät angezeigt, schließe das Kabel erneut an und prüfe, ob das Gerät entsperrt ist.

## Systemvoraussetzungen

- macOS 12.3 oder neuer

## Installation

### Option 1: Installation mit einer Zeile (empfohlen, keine Gatekeeper-Warnung)

Öffne Terminal, füge diese Zeile ein und drücke den Zeilenschalter:

```bash
curl -fsSL https://dl.tinyrecorder.app/install.sh | bash
```

Das Skript lädt die neueste Version direkt herunter (kein GitHub-Konto erforderlich; bei Bedarf wird automatisch auf GitHub zurückgegriffen), prüft ihre SHA-256-Prüfsumme und Codesignatur, installiert sie im Ordner „Programme“ und öffnet sie. Mit curl geladene Dateien tragen keine Quarantäne-Markierung, daher blockiert macOS den ersten Start nicht. Das Skript ist kurz – du kannst es gern vorher [ansehen](../install.sh).

### Option 2: Homebrew

```bash
brew install --cask 33to9/tap/tinyrecorder
```

Wenn du den Tap separat mit `brew tap 33to9/tap` hinzugefügt hast, liest Homebrew 7 und neuer seine Casks erst nach `brew trust 33to9/tap`. Der Befehl oben erledigt das automatisch.

### Option 3: DMG

Lade die neueste Datei `TinyRecorder_vX.Y.Z.dmg` direkt über [tinyrecorder.app](https://www.tinyrecorder.app/de/download) (kein GitHub-Konto erforderlich) oder über [GitHub Releases](https://github.com/33to9/TinyRecorder/releases/latest) herunter, öffne sie und ziehe TinyRecorder in den Ordner „Programme“.

Die App ist nicht von Apple notarisiert, daher blockiert macOS den ersten Start einmalig:
- **macOS 15 und neuer**: Doppelklicke auf die App (eine Warnung erscheint), öffne dann **Systemeinstellungen → Datenschutz & Sicherheit**, scrolle nach unten und klicke auf **Dennoch öffnen**
- **macOS 12–14**: Klicke mit der rechten Maustaste auf die App → **Öffnen**

### Aktualisieren

Verwende **Nach Updates suchen …** in der App: Du musst nichts selbst laden, es erscheint keine Gatekeeper-Warnung und deine Berechtigungen bleiben erhalten.

## Benötigte Berechtigungen

| Berechtigung | Verwendet für |
|---|---|
| Bildschirmaufnahme | Aufnahme von Bildschirm, Fenster, App oder Systemaudio |
| Mikrofon | Aufnahme deiner Stimme |
| Kamera | Kameraeinblendung, Moderatorüberlagerung und Aufnahme eines iPhone oder iPad |
| Bedienungshilfen (optional) | Nur erforderlich, wenn du in der Fensterauswahl Größen-Vorgaben (z. B. 720p / 1080p) verwendest |

### Einrichtung beim ersten Start

Beim ersten Start öffnet sich eine kurze Schritt-für-Schritt-Anleitung:

1. **Bildschirmaufnahme**: Klicke auf **Berechtigung erteilen** und aktiviere dann **TinyRecorder** unter **Systemeinstellungen → Datenschutz & Sicherheit → Bildschirm- & Systemaudioaufnahme**. Sobald die Anleitung ein grünes Häkchen zeigt, startet TinyRecorder nach 3 Sekunden automatisch neu (oder du startest es sofort neu).
2. **Mikrofon** (optional): Erlaube den Zugriff gleich, wenn du kommentierst – so wird deine erste Aufnahme nicht durch eine Systemabfrage unterbrochen.
3. **Standardformat**: H.265 / H.264 und MP4 / MOV – später in den Einstellungen änderbar.
4. **Los geht’s**: Zeigt dir, wo die Aufnahme beginnt (Symbol in der Menüleiste / Dock), und öffnet die Aufnahme-Symbolleiste.

### Die Anleitung zur Berechtigung erscheint nach einem Update immer wieder

Seit Version 1.7.15 ist die App mit einem festen Zertifikat signiert, daher bleibt die Berechtigung bei Updates in der App erhalten. Normalerweise siehst du die Anleitung nur noch beim Update von einer älteren Version.

Ist der Schalter für TinyRecorder bereits aktiviert, bleibt er nicht aktiviert oder öffnet jede Taste weiterhin die Anleitung zur Berechtigung, gehört der Berechtigungseintrag in macOS zu einem älteren Build (macOS bindet die Berechtigung an die Codesignatur der App, und diese Signatur hat sich geändert). Du kannst das auf eine der folgenden Arten beheben:

- Klicke in der Anleitung zur Berechtigung auf **Berechtigung zurücksetzen & neu starten** und erteile die Berechtigung dann erneut; oder
- **Einstellungen → Allgemein → Berechtigungen → Berechtigung für Bildschirmaufnahme → Reparieren …**; oder
- Beende TinyRecorder, führe `tccutil reset ScreenCapture com.33to9.TinyRecorder` im Terminal aus, öffne TinyRecorder erneut und erteile die Berechtigung noch einmal.

## Datenschutz

Deine Aufnahmen verlassen nie deinen Mac. Um die App zu verbessern, sendet TinyRecorder anonyme Nutzungsstatistiken über [TelemetryDeck](https://telemetrydeck.com/privacy/): App- und macOS-Version, Sprache und Mac-Modell sowie für jede Aufnahme Art (Bildschirm, Fenster, Bereich, Audio usw.), Format, Encoder, Bildrate, ob das Mikrofon an war, dessen Verstärkung, ob „Systemmitteilungen ausblenden“ aktiv war, Länge, ob sie gespeichert wurde, und bei einem Fehler einen Fehlercode. Jede Aufnahme erhält eine eigene zufällige ID, damit diese Angaben zusammengehören; sie ist weder mit dir noch mit der Datei verknüpft. Das Öffnen einer Aufnahme-Auswahl, das Auswählen eines Ziels oder das Schließen ohne Start wird ebenfalls mit einer eigenen zufälligen Auswahl-ID erfasst; wenn die App während einer Aufnahme oder beim Speichern beendet wird oder abstürzt, meldet der nächste Start den unvollständigen Versuch (nur mit dieser zufälligen ID, Art, Quelle und letzter Phase). Außerdem wird gemeldet, welche Schritte der Ersteinrichtung du erreicht oder übersprungen hast, ob der Zugriff auf Bildschirmaufnahme und Mikrofon angefragt und erteilt wurde, welche Aktion in der schwebenden Vorschau genutzt wurde (z. B. Ziehen, Kopieren, Trimmen oder Teilen samt Dateityp), ob integrierte GIF- oder kompakte MP4-Exporte erfolgreich waren (inkl. Dauer, Größenverhältnis-Bereich oder Fehlergrund und Fehlercode), ob ein getrenntes externes Mikrofon auf das Standardmikrofon zurückgefallen ist, welches Fenstergrößen-Preset genutzt wurde und ob ein Kurzbefehl oder Skript nach der Aufnahme erfolgreich lief. Zu jeder Aufnahme wird außerdem vermerkt, wo du sie gestartet hast (Symbolleiste, Menüleiste, Tastenkürzel, Skript, URL-Link oder Befehlszeile) und ob es deine erste war. Niemals gesendet werden deine Aufnahmen, Dateinamen, Ordner, Fenster- oder App-Titel und Fehlermeldungen. Es gibt kein Konto und keine Benutzer-ID: Die App erzeugt eine zufällige Kennung, die vor dem Senden gehasht wird, und TelemetryDeck speichert keine IP-Adressen. Zum Abschalten öffne Einstellungen › Allgemein › Datenschutz und deaktiviere „Anonyme Nutzungsdaten teilen“.

Die Nutzungsstatistik ist standardmäßig eingeschaltet. Alle Details: [Datenschutzseite](https://www.tinyrecorder.app/de/privacy).

## Befehlszeilenwerkzeug

TinyRecorder bringt den Befehl `tinyrecorder` mit. Homebrew richtet ihn bei der Installation ein, und das Ein-Zeilen-Installationsskript verlinkt ihn, wenn dafür kein Passwort nötig ist. Andernfalls wähle **TinyRecorder › Befehlszeilenwerkzeug installieren …** (auch unter Einstellungen › Allgemein, ab Version 1.8.22) oder führe einmal aus:

```bash
sudo mkdir -p /usr/local/bin && sudo ln -sfn /Applications/TinyRecorder.app/Contents/Resources/tinyrecorder /usr/local/bin/tinyrecorder
```

Danach zum Beispiel:

```bash
tinyrecorder record screen 1 --duration 10
tinyrecorder list windows --app TextEdit          # Fenster-IDs, Titel und Größen
tinyrecorder record window --id 1234 --output ~/Desktop/demo.mp4
tinyrecorder status
tinyrecorder stop
tinyrecorder record area 0,0,1280,720 --duration 5 --quiet
tinyrecorder frames ~/Desktop/demo.mp4 --sheet    # ein Bild, das zeigt, was aufgenommen wurde
tinyrecorder screenshot window --id 1234 --output shot.png
tinyrecorder doctor                               # prüft die Berechtigungen und den Speicherordner
```

`record` wartet, bis die Aufnahme wirklich läuft, `stop` wartet, bis die Datei gespeichert ist, und gibt ihren Pfad aus, und mit `--json` geben Befehle JSON aus (ein JSON-Objekt bzw. bei `list` ein JSON-Array).

- `list displays`, `list windows` und `list apps` zeigen, was sich aufnehmen lässt, mit Bildschirmnummern und Fenster-IDs.
- `record area X,Y,WIDTH,HEIGHT` nimmt einen Bereich auf, angegeben in Punkten ab der linken oberen Ecke des Bildschirms (`--display N` für einen anderen Bildschirm), ganz ohne Aufziehen mit der Maus.
- `screenshot` speichert ein PNG (oder JPEG bei `.jpg`/`.jpeg` in `--output`) eines Bildschirms, eines Fensters oder eines Bereichs und gibt seinen Pfad aus. Dafür nutzt es die Berechtigung für Bildschirmaufnahme von TinyRecorder, dein Terminal braucht also keine eigene (ab macOS 14).
- `--output PATH` speichert die Aufnahme unter diesem Namen. `config --format mp4|mov --codec h264|h265` legt Dateiformat und Codec fest.
- `--quiet` startet sofort und zeigt danach keine Vorschau, sodass nichts die Aufnahme oder den nächsten Screenshot stört (`--no-countdown` und `--no-preview` übernehmen jeweils nur eines davon).
- `frames FILE` speichert Standbilder aus einer Aufnahme (`--every 2`, `--count 8` oder `--sheet` für einen einzigen Kontaktbogen mit Zeitangaben), damit ein Agent prüfen kann, was er aufgenommen hat, ohne das Video abzuspielen.
- `doctor` prüft, ob alles Nötige vorhanden ist: die Berechtigung für Bildschirmaufnahme, die Erlaubnis, TinyRecorder zu steuern, der Befehl im PATH und der Speicherordner. `config --show` gibt die aktuellen Einstellungen aus.
- `skill` gibt eine fertige Anleitung für KI-Coding-Agenten aus (`--json` liefert JSON). `completion zsh` und `completion bash` geben Shell-Vervollständigungsskripte aus.

Alle Befehle und Optionen zeigt `tinyrecorder help`. `list`, `screenshot`, `record area X,Y,WIDTH,HEIGHT`, `--id`, `--output`, `--format` und `--codec` setzen Version 1.8.25 oder neuer voraus; `doctor`, `frames`, `config --show`, `--quiet`, `--no-countdown` und `--no-preview` setzen 1.8.26 oder neuer voraus; `skill` und `completion` setzen 1.8.57 oder neuer voraus.

### Mit KI-Agenten nutzen

Coding-Agenten wie Claude Code, Codex oder Cursor führen Terminalbefehle aus und können deshalb mit `tinyrecorder` den Bildschirm aufnehmen, etwa einen nachgestellten Fehler oder eine Demo einer gerade gebauten Funktion. Führe `tinyrecorder skill` aus, um die aktuelle Anleitung auszugeben, oder füge Folgendes in die `CLAUDE.md` oder `AGENTS.md` deines Projekts ein:

```markdown
## Bildschirmaufnahme
TinyRecorder ist installiert. Mit dem Befehl `tinyrecorder` lässt sich der Bildschirm aufnehmen:
- Schlägt ein Befehl fehl, führe `tinyrecorder doctor` aus und sag mir, was er meldet.
- `tinyrecorder record screen 1 --duration 15 --quiet --json` nimmt den Hauptbildschirm 15 Sekunden lang auf und gibt {"file": "<PFAD>"} aus.
- `tinyrecorder frames <PFAD> --sheet --json` speichert ein Bild mit Einzelbildern aus der Aufnahme; sieh es dir an, um zu prüfen, was aufgenommen wurde.
- `tinyrecorder list windows --json` listet die Fenster mit ihren IDs auf; `tinyrecorder record window --id <ID>` startet die Aufnahme eines Fensters, und `tinyrecorder stop --json` beendet sie und gibt die Datei aus.
- `tinyrecorder screenshot window --id <ID> --json` (oder `screenshot screen 1`) speichert ein PNG und gibt {"file": "<PFAD>"} aus.
- `--output <PFAD>` bei `record` legt fest, wo die Aufnahme gespeichert wird.
- `tinyrecorder status --json` zeigt, ob gerade aufgenommen wird.
Fehler gehen nach stderr, der Exit-Status ist dann ungleich 0. Alle Optionen zeigt `tinyrecorder help`.
```

macOS fragt trotzdem einmal nach der Berechtigung für die Bildschirmaufnahme und danach, ob das Terminal TinyRecorder steuern darf, und die Menüleiste zeigt eine laufende Aufnahme an. Es wird also nichts aufgenommen, ohne dass du es siehst.

## URL-Schema

Für Raycast, Alfred, Kurzbefehle und Stream Deck unterstützt TinyRecorder auch `tinyrecorder://`-Links (ab Version 1.8.57). Aktiviere zuerst **Automatisierung über URL-Schema erlauben** unter **Einstellungen → Allgemein** (standardmäßig aus, damit Weblinks keine Aufnahmen auslösen können).

- `tinyrecorder://toggle` – startet die Aufnahme des zuletzt gewählten (oder aktiven) Bildschirms oder stoppt die laufende Aufnahme
- `tinyrecorder://toggle-copy` – startet/stoppt die Aufnahme und kopiert die fertige Datei in die Zwischenablage
- `tinyrecorder://record/screen`, `record/area`, `record/window`, `record/app`, `record/audio` – startet eine Aufnahme oder öffnet die Auswahl (`?display=N` für `screen`/`toggle`, `?copy=1` und `?quiet=1` für `screen`/`area`/`audio`/`toggle`)
- `tinyrecorder://stop`, `pause`, `resume`, `mute`, `discard`, `open-folder` – steuert eine laufende Aufnahme oder öffnet den Speicherordner

## Aktionen nach der Aufnahme

Unter **Einstellungen → Aufnahme → Nach der Aufnahme** (ab Version 1.8.57) kannst du nach jedem Speichern optional einen **macOS-Kurzbefehl** oder ein ausführbares **Eigenes Skript** im Hintergrund starten (bei `--quiet` / `?quiet=1` übersprungen). TinyRecorder übergibt den Dateipfad als Kurzbefehl-Eingabe bzw. als `$1` und `TINYRECORDER_FILE` (samt `TINYRECORDER_TYPE`).

## Automatisierung (AppleScript)

TinyRecorder lässt sich per AppleScript steuern. So kannst du Aufnahmen aus dem Terminal, der Kurzbefehle-App (Aktion **AppleScript ausführen**), Raycast, Alfred, Keyboard Maestro oder eigenen Skripten starten und stoppen.

Im Terminal:

```bash
osascript -e 'tell application "TinyRecorder" to record screen numbered 1'
osascript -e 'tell application "TinyRecorder" to stop recording'
```

Beim ersten Mal fragt macOS, ob die App, die das Skript ausführt (z. B. Terminal), TinyRecorder steuern darf. Klicke auf **OK**. Später lässt sich das unter **Systemeinstellungen → Datenschutz & Sicherheit → Automation** ändern.

| Befehl | Funktion |
|---|---|
| `record screen numbered 1` | Nimmt Bildschirm 1 auf (Zählung beginnt bei 1). Ohne `numbered` öffnet sich die Bildschirmauswahl |
| `record application named "Safari"` | Nimmt eine App anhand ihres Namens auf. Ohne `named` öffnet sich die App-Auswahl |
| `record window titled "Titel" in application "Safari"` | Nimmt ein Fenster anhand seines genauen Titels auf; `in application` ist optional. Ohne `titled` öffnet sich die Fensterauswahl |
| `record window identified by 1234` | Nimmt das Fenster mit dieser ID auf (siehe `list targets`) |
| `record screen area` | Öffnet die Bereichsauswahl; du ziehst den Bereich mit der Maus auf |
| `record screen area rectangle "0,0,1280,720"` | Nimmt diesen Bereich auf: x, y, Breite und Höhe in Punkten ab der linken oberen Ecke des Bildschirms. Mit `display number 2` für einen anderen Bildschirm |
| `record system audio` | Nimmt nur den Systemton auf. Mit `microphone true` wird bei dieser Aufnahme auch das Mikrofon aufgenommen |
| `pause recording` / `resume recording` | Pausiert / setzt die Aufnahme fort |
| `stop recording` | Stoppt und speichert die Aufnahme |
| `stop recording with waiting until saved` | Stoppt die Aufnahme, wartet, bis die Datei gespeichert ist (einschließlich Audio-Mischung oder Umwandlung), und gibt ihren Pfad zurück. Schlägt das Speichern fehl, kommt ein Fehler zurück. |
| `recording status` | Gibt den Status zurück (idle, countdown, starting, recording oder paused) und während einer Aufnahme ihre Art und die bisher aufgenommenen Sekunden. |
| `discard recording` | Stoppt die Aufnahme und verwirft die unfertige Datei dauerhaft |
| `list targets showing "windows"` | Listet die aufnehmbaren Fenster mit ihren IDs auf, eines pro Zeile. Auch `"displays"` und `"apps"`; mit `in application "Safari"` eingrenzen oder mit `json true` als JSON ausgeben |
| `diagnose` | Prüft die Berechtigungen für Bildschirmaufnahme und Mikrofon sowie den Speicherordner und listet die Einstellungen auf: eine Zeile pro Eintrag (Art, Status, Name, Wert) oder mit `json true` als JSON |
| `extract frames from file "/path/demo.mp4"` | Speichert Standbilder aus einer Aufnahme und gibt ihre Pfade zurück. Möglich sind `interval 2`, `frame count 8`, `contact sheet true`, `maximum width 640` oder `saving to "/folder"` |
| `take screenshot` | Speichert ein PNG von Bildschirm 1 und gibt seinen Pfad zurück (ab macOS 14). Möglich sind `display number 2`, `window identified by 1234`, `window titled "Titel"` oder `rectangle "x,y,w,h"` sowie `saving to "~/shot.png"` |
| `configure …` | Ändert Aufnahmeeinstellungen (siehe unten) |

`configure` akzeptiert beliebige der folgenden Parameter. Die Änderungen werden gespeichert, genau wie in den Einstellungen, und während einer Aufnahme ist der Befehl nicht möglich.

| Parameter | Wert |
|---|---|
| `fps` | 10, 15, 24, 30, 60, 90, 120, 144 oder 240 |
| `quality` | 1 = niedrig, 2 = mittel, 3 = hoch |
| `hires` | `true` nimmt in Retina-Auflösung auf |
| `cursor` | Mauszeiger aufnehmen |
| `sound` | System- / App-Ton aufnehmen |
| `microphone` | Mikrofon aufnehmen |
| `mic device` | Name des Eingabegeräts oder `"default"` |
| `hdr` | In HDR aufnehmen (ab macOS 15) |
| `save folder` | Ordner für Aufnahmen; er muss existieren, `~` ist erlaubt |
| `file format` | `"mp4"` oder `"mov"` |
| `video codec` | `"h264"` oder `"h265"` |
| `countdown` | Verzögerung vor der Aufnahme, in Sekunden (0 bis 99) |
| `show preview` | Nach dem Speichern die Vorschau-Miniatur anzeigen |

Beispiel: Bildschirm 1 eine Minute lang aufnehmen.

```applescript
tell application "TinyRecorder"
    configure fps 30 quality 2 cursor true save folder "~/Movies"
    record screen numbered 1
end tell
delay 60
tell application "TinyRecorder" to stop recording
```

Gut zu wissen:
- Die Aufnahmebefehle kehren sofort zurück. Ist **Verzögerung vor der Aufnahme** eingestellt (Einstellungen → Aufnahme), beginnt die Aufnahme erst nach dem Countdown – rechne diese Zeit zu `delay` hinzu.
- Während des Countdowns bricht `stop recording` oder `discard recording` die Aufnahme ab, bevor sie beginnt; ein weiterer Aufnahmebefehl wird abgelehnt, als liefe bereits eine Aufnahme.
- Jeder Aufnahmebefehl (außer denen, die eine Auswahl öffnen) akzeptiert `showing preview false`, um danach weder Vorschau noch Trimmen-Fenster noch Mitteilung anzuzeigen, sowie `countdown 0`, um sofort zu starten – jeweils nur für diese Aufnahme.
- Jeder Aufnahmebefehl (außer denen, die eine Auswahl öffnen) akzeptiert `saving to "/path/name"`: Die Aufnahme wird dort gespeichert, mit der Endung des aktuellen Formats. Der Ordner muss existieren, und eine vorhandene Datei wird nie ersetzt.
- Passt ein Titel auf mehrere Fenster, gibt der Befehl einen Fehler zurück; nimm dann die ID des Fensters. Hat eine App Fenster auf mehreren Bildschirmen, öffnet TinyRecorder die Auswahl, damit du selbst wählst, und der Befehl gibt einen Fehler zurück.
- Fehler (Aufnahme läuft bereits, keine Aufnahme aktiv, keine Berechtigung für Bildschirmaufnahme) werden an das Skript zurückgegeben; `osascript` endet dann mit einem Fehler. Das gilt auch für eine ungültige Bildschirmnummer und eine App oder ein Fenster, das nicht gefunden wird; es erscheint kein Dialog.
- `pause`, `resume` und `discard` funktionieren nicht bei iPhone-/iPad-Aufnahmen; `stop recording` schon.

## Aus dem Quellcode kompilieren

Voraussetzungen: Xcode 15 oder neuer mit macOS SDK.

```bash
git clone https://github.com/33to9/TinyRecorder.git
cd TinyRecorder
open TinyRecorder.xcodeproj
# Schema „TinyRecorder“ auswählen, dann bauen (⌘B / ⌘R)
```

Die CI kompiliert über GitHub Actions (`.github/workflows/build.yml`) – pushe ein Tag `v*`, um ein Release zu veröffentlichen.

## TinyRecorder unterstützen

TinyRecorder ist 100 % kostenlos und Open Source – ohne Konto, Wasserzeichen oder Werbung. Wenn dir die App hilft, kannst du das Projekt auf [Buy Me a Coffee](https://buymeacoffee.com/tinyrecorder) unterstützen, um die jährliche Apple-Notarisierungsgebühr (99 $/Jahr) und die laufende macOS-Pflege mitzufinanzieren.

Fehlerberichte und Funktionswünsche bitte bevorzugt über [GitHub Issues](https://github.com/33to9/TinyRecorder/issues) melden. Für Datenschutz-, Sicherheits-, Presse- oder private Anfragen erreichst du uns unter [hi@tinyrecorder.app](mailto:hi@tinyrecorder.app).

## Lizenz & Danksagungen

Dieses Projekt steht unter der Lizenz **AGPL-3.0** (siehe [LICENSE](../LICENSE)).

TinyRecorder ist eine von der Community gepflegte Fortführung von [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) von [lihaoyun6](https://github.com/lihaoyun6) (dessen Entwicklung Mitte 2025 endete), einschließlich der Korrekturen für die Menüleisten-Steuerung unter macOS 27 (Upstream [#295](https://github.com/lihaoyun6/QuickRecorder/issues/295) / [#296](https://github.com/lihaoyun6/QuickRecorder/issues/296)) sowie laufender Funktions- und Kompatibilitäts-Updates.

- Ursprüngliches Projekt: [QuickRecorder](https://github.com/lihaoyun6/QuickRecorder) — Copyright © 2024 [lihaoyun6](https://github.com/lihaoyun6)
- Aufnahme-Engine teilweise abgeleitet von [Azayaka](https://github.com/Mnpn/Azayaka) von @Mnpn
- Gepflegt von [33to9](https://github.com/33to9) — Copyright © 2026–2027
