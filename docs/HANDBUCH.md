# Pulsrack — Ausführliches Benutzer- & Architektur-Handbuch

**Pulsrack** ist eine Hardware-zentrierte Studio-, Sound-Design-, Librarian- und Live-Performance-Anwendung für den **Elektron Analog Rytm MKI/MKII (OS 1.50–1.72+)** und den **Elektron Analog Four MKI/MKII**.

Dieses Handbuch erklärt die Sicherheitsarchitektur („Nur Lesen“ & verifiziertes Senden), die Ersteinrichtung beider Elektron-Geräte, alle **13 Arbeitsbereiche**, sämtliche **Tastenkürzel**, die **KI- & MCP-Steuerung** sowie die Unterschiede zwischen der **macOS-** und der **Windows-Version**.

---

## Inhaltsverzeichnis

1. [Sicherheitskonzept: „Nur Lesen“ & Verifiziertes SysEx-Senden](#1-sicherheitskonzept-nur-lesen--verifiziertes-sysex-senden)
2. [Hardware-Ersteinrichtung (Analog Rytm & Analog Four)](#2-hardware-ersteinrichtung-analog-rytm--analog-four)
3. [Die 13 Arbeitsbereiche im Detail](#3-die-13-arbeitsbereiche-im-detail)
4. [KI-Co-Pilot & Live-MCP-Server (`pulsrack mcp`)](#4-ki-co-pilot--live-mcp-server-pulsrack-mcp)
5. [Alle Tastenkürzel auf einen Blick](#5-alle-tastenkürzel-auf-einen-blick)
6. [Unterstützte Dateiformate & Speicherorte](#6-unterstützte-dateiformate--speicherorte)
7. [Plattformen: macOS & Windows](#7-plattformen-macos--windows)
8. [Software-Architektur (`Pulsrack` & `PulsrackKit`)](#8-software-architektur-pulsrack--pulsrackkit)

---

## 1. Sicherheitskonzept: „Nur Lesen“ & Verifiziertes SysEx-Senden

Im Live- und Studio-Betrieb darf kein Programm ungefragt ein ungespeichertes Hardware-Kit oder Pattern überschreiben. Pulsrack setzt deshalb vier Schutzschichten durch:

1. **Hardware-Schreibsperre („Nur Lesen“ / `MIDIWriteGate`)**  
   Beim Start von Pulsrack ist **Nur Lesen** aktiv. Das `MIDIWriteGate` lässt in diesem Zustand ausschließlich **bytegenau geprüfte Lese-Anfragen** (Geräte-Identität `0x01`, OS-Version `0x02` sowie Dump-Requests für Kit, Pattern und Sound) zum MIDI-Ausgang durch. Weder Noten, CCs/NRPNs, Clock/Start/Stopp noch SysEx-Dumps können das Gerät verändern, bis du „Nur Lesen“ bewusst in der Oberfläche ausschaltest.
2. **Automatisches Lesen & Backup vor jedem Senden**  
   Bevor Pulsrack ein Kit, Pattern oder einen Spur-Sound in den Arbeitsspeicher (Workbuffer) des Analog Rytm schreibt, liest es zuerst den aktuellen Stand vom Gerät und legt eine vollständige `.syx`-Sicherungsdatei im Ordner `Backups/` an.
3. **Konflikterkennung (`SeenStore`)**  
   Hat jemand seit dem letzten Lesen direkt an den Reglern des Analog Rytm gedreht, erkennt Pulsrack die Abweichung gegenüber dem zuletzt gesehenen Stand und fragt nach, statt Änderungen am Gerät stillschweigend zu überschreiben.
4. **Bytegenaues Readback & Rollback (`VerifiedWrite` & `SendLog`)**  
   Nach jedem Senden liest Pulsrack den Arbeitsspeicher erneut vom Rytm zurück und vergleicht ihn Byte für Byte. Weicht die Antwort ab, sichert Pulsrack den vorgefundenen Stand und schreibt automatisch das vorherige Backup zurück. Jede Übertragung erscheint im Arbeitsbereich **Verlauf (`⌘Y`)** und lässt sich per Klick oder `⌥⌘Z` rückgängig machen.

> **Wichtig:** Pulsrack schreibt SysEx-Kits, -Patterns und -Sounds gezielt in den **Arbeitsspeicher (Workbuffer)** des Analog Rytm – gespeicherte Projekt-Plätze auf dem +Drive bleiben unberührt, bis du am Gerät selbst speicherst.

---

## 2. Hardware-Ersteinrichtung (Analog Rytm & Analog Four)

### Schritt 1: USB- & Port-Konfiguration an den Geräten

Öffne an **Analog Rytm** und **Analog Four** jeweils `GLOBAL > MIDI CONFIG`:

- **`USB CONFIG`**: `USB MIDI` oder `USB AUDIO/MIDI` *(Overbridge-Editoren und Elektron Transfer während SysEx-Übertragungen schließen, damit kein zweites Programm gleichzeitig denselben Port abfragt)*.
- **`PORT CONFIG`**:
  - `INPUT FROM`: `USB` (oder `USB+MIDI` bei DIN-Verkabelung)
  - `OUTPUT TO`: `USB` (oder `USB+MIDI`)
  - `OUTPUT CH`: `TRK CH` (damit Pad-Anschläge und Reglerbewegungen spurgenau in Pulsrack gespiegelt werden)
  - `PARAM OUTPUT`: `NRPN` (empfohlen für volle 14-Bit-Auflösung; `CC` wird ebenfalls unterstützt)
  - `RECEIVE NOTES`: **AN**
  - `RECEIVE CC/NRPN`: **AN**
- **`CHANNELS`** (Standardbelegung in Pulsrack, unter `Einstellungen > MIDI & Gerät` anpassbar):
  - Rytm Spuren `1–12`: MIDI-Kanäle `1–12`, FX: `13`, Auto-Channel: `14`, Performance: `15`.
  - Analog Four Spuren `1–4`: MIDI-Kanäle `1–4` (auf dem eigenen USB-MIDI-Port des Analog Four).

### Schritt 2: Takt & Transport (`MIDI CONFIG > SYNC`)

Es darf immer nur **genau einen** Taktgeber geben:

- **Variante A — Pulsrack gibt den Takt (`⌥⌘K`)**:  
  An Rytm & Analog Four: `CLOCK RECEIVE` **AN**, `TRANSPORT RECEIVE` **AN**, `CLOCK SEND` **AUS**, `TRANSPORT SEND` **AUS**, `PRG CH RECEIVE` **AN** (für Pattern-Wechsel `A01–H16`).
- **Variante B — Rytm gibt den Takt**:  
  In Pulsrack bleibt die eigene Clock **AUS**. Sendet der Rytm Clock an Pulsrack, während Pulsracks Clock läuft, warnt Pulsrack automatisch vor doppelter Clock.

### Schritt 3: Geräte in Pulsrack erkennen (`⌥⌘E`)

1. Lass **„Nur Lesen“** eingeschaltet.
2. Wähle im Menü **Geräte > Geräte erkennen (`⌥⌘E`)** (oder im Terminal `pulsrack midi discover`).
3. Pulsrack erkennt angeschlossene Elektron-Geräte inklusive Modell und Firmware-Version (verifiziert u. a. mit **Analog Rytm MKII OS 1.72** und **Analog Four MKII OS 1.55B**).
4. Klicke auf **Anschlüsse übernehmen** und teste gefahrlos **Kit vom Rytm holen (`⇧⌘G`)**.

---

## 3. Die 13 Arbeitsbereiche im Detail

Über die linke Navigationsleiste (oder `⌘1` bis `⌘0`, `⌘U`, `⌘B`, `⌘Y`) wechselst du verzögerungsfrei zwischen allen Ansichten. Oben oder per `⇧⌘T` schaltest du zwischen **Analog Rytm**, **Analog Four** und dem **kombinierten Rig** um; per `⇧⌘D` wechselst du jederzeit zwischen **Dunkel- und Hellmodus**.

### 1. Kit (`⌘1`) — Faceplate & 6-Block-Voice-Editor
![Kit-Arbeitsbereich](screenshots/kit-dark.png)
- **Obere Hälfte**: 12 anschlagsdynamische Rytm-Pads (`BD` bis `CB`) mit **7 Pad-Modi** (`Track`, `Init`, `Solo`, `Mute`, `Eng`, `Lock`, `Link`), schnellen **Kit-Flavors** (*Subs*, *Tonal*, *Snap*, *Dark*, *Dirty*, *Sparkle*), Parameter-/Spur-Locks, Resonanz-Sicherheitsdeckel und **12-Slot-Snapshot-Morphing** (stufenloser A↔B-Fader über alle ungesperrten Parameter).
- **Untere Hälfte**: Gleichzeitige Darstellung aller 6 Synthese-Blöcke einer Stimme ohne Menü-Diving: **`TRG`**, **`SYN`** (alle **34 Synthese-Maschinen** bis OS 1.70 inkl. *SY Raw*, *SY Chip*, *HH Lab*, *BD Acoustic*, *SD Acoustic*, *SY Dual VCO* mit Hardware-Spur-Validierung), **`SMP`**, **`FLT`**, **`AMP`** und **`LFO`**. Über die Sub-Tabs wechselst du zu **`MFX`** (Delay, Reverb, Distortion, Compressor, FX-LFO), **`MOD`** (Velocity- & Aftertouch-Modulationsmatrix, Retrig) und **`STN`** (Stimm- & Routing-Optionen).
- **Analog-Four-Ansicht (`⇧⌘T`)**: 4 vollwertige Analog-Synth-Stimmen (`OSC1`, `OSC2`, Dual-Filter `FILT`, `AMP`, `ENV`, `ARP/LFO`) plus `FX` & `CV`, harmonische Klangrezepte (*Acid 303*, *Dub Chords*, *Sub Bass*, *Berlin Lead*, *Warm Pad*, *FM Pluck*) und 12 A4-Snapshots.

### 2. Mixer (`⌘2`) — 12-Kanal-Konsole, XY-Vektor-Pads & Auto-Mix
![Mixer-Arbeitsbereich](screenshots/mixer-dark.png)
- **12 Kanalzüge** mit Level, Pan, Delay-/Reverb-Sends, Mute/Solo und Echtzeit- Eingangspegelanzeigen.
- **Drei 2D-Vektor-Pads** (`Filter`, `Drive`, `FX`) für mehrspurige Live-Sweeps mit der Maus oder dem Trackpad.
- **Auto-Mix (`⌥⌘M`)**: Misst über CoreAudio die reale Lautheit der Einzelspuren und balanciert die Fader mit ausreichend Headroom unterhalb des Clippings aus.

### 3. Chromatisch (`⌘3`) — 5-Oktaven-Performance-Grid
![Chromatisch-Arbeitsbereich](screenshots/chromatic-dark.png)
- 60 farbcodierte Pads über 5 Oktaven zum melodischen Einspielen tonaler Drum-Maschinen (*SY Raw*, *SY Dual VCO*, *BD Plastic*, Samples) und Analog-Four-Stimmen, inklusive Skalen-Filterung.

### 4. Pattern (`⌘4`) — 64-Step-Sequencer, Euklid & Dilla-Humanize
![Pattern-Arbeitsbereich](screenshots/pattern-dark.png)
- **64-Step-Matrix** über alle 12 Rytm-Spuren + MFX-Spur mit polymetrischen Spurlängen (`1–64`), Teiler-/Multiplikator-Geschwindigkeiten (`1/8×` bis `2×`) und Swing.
- **Bjorklund-Euklid-Generator** (`Pulses`, `Steps`, `Rotate`), Genre-Groove-Vorlagen (*Techno*, *Electro*, *Breakbeat*, *IDM*, *Deep House*, *Boom Bap*) und **Dilla-Humanize (`⇧⌘H`)** für organisches Microtiming.
- **Step-Inspektor**: Pro Schritt Note, Velocity, Länge, Microtiming, Retrig, **Trig Conditions (`TRC`)** (Wahrscheinlichkeiten, `A:B`-Zyklen, `FILL` / `!FILL`, `PRE` / `!PRE`, `NEI`) und bis zu **72 Parameter-Lock-Spuren** (exakt passend zum binären Rytm-Pattern-Dump).

### 5. Scenes (`⌘5`) — 12 Scenes & 12 Performance-Makros
![Scenes-Arbeitsbereich](screenshots/scenes-dark.png)
- Übersichtliche Zweispalten-Editoren für alle **12 Scene-Pads** (Schaltzustände) und **12 Performance-Pads** (druckempfindliche Makro-Offsets bis ±128, max. 48 Ziele je Seite).
- Werkzeuge: *Erzeugen*, *Zufall*, *Morph*, *Invertieren*, *Verdichten (Collapse)*, Pad-Sperren sowie **Ins Kit übernehmen (`⌘↩` / Commit)** – brennt einen gelungenen Scene-/Performance-Zustand dauerhaft in die Grundwerte des Kits ein.

### 6. Live (`⌘6`) — Bank-/Slot-Matrix & Direktzugriff
![Live-Arbeitsbereich](screenshots/live-dark.png)
- Schnelle Bühnenmatrix für alle **8 Bänke (`A–H`) × 16 Patterns (`1–16` = `A01–H16`)** und Kits, kombiniert mit großen Mute-/Solo-Tastern und Performance-Fadern für einhändiges Performen.

### 7. Projekte (`⌘7`) — Konfliktfreier `A↔B`-Projekt-Librarian
![Projekte-Arbeitsbereich](screenshots/projects-dark.png)
- Öffnet **Projekt A** und **Projekt B** nebeneinander.
- Beim Kopieren oder Verschieben einzelner Pattern-Slots (`A01–H16`) zwischen zwei Elektron-Projekten nimmt Pulsrack die **verknüpften Rytm- und Analog-Four-Kits automatisch konfliktfrei mit**, ohne andere Patterns im Zielprojekt zu beschädigen, die sich ein Kit teilen.

### 8. Sound-Pool (`⌘8`) — `.arsnd`- & `.syx`-Klangverwaltung
- Durchsucht hunderte Sounds nach Name, Maschine oder Herkunft und filtert optional automatisch auf Synthese-Maschinen, die auf der aktuell gewählten Hardware-Spur erlaubt sind.
- Liest einzelne Spur-Sounds (`⌥⌘G`) oder den kompletten **128-Slot-Sound-Pool** vom Rytm und sendet gewählte Sounds verifiziert mit Backup auf die Zielspur (`⌥⌘P`).

### 9. Aufnahme (`⌘9`) — Mehrspur-Audio- & MIDI-Recorder *(macOS CoreAudio)*
- Nimmt alle scharfgeschalteten Audio-Eingänge (z. B. USB-Audio oder Overbridge-Einzelausgänge) als separate WAV-Stems plus zeitgenaue `MIDI.mid`-Datei in `~/Musik/Pulsrack Recordings/` auf (`⌥⌘R`) – auf Wunsch synchron gekoppelt mit Sequencer-Start/Stopp.

### 10. Plugins (`⌘U`) — Audio-Unit-Rack (`AUv2`/`AUv3`) *(macOS AudioToolbox)*
- Hostet pro Drum-Kanal ein macOS-Audio-Unit-Instrument und bis zu zwei Effekt-Plugins in eigenen Prozessen (`.loadOutOfProcess`), inklusive eigenem MIDI-Clip-Looper und Hardware-Audio-Durchschleifung.

### 11. Setlist (`⌘B`) — Live-Dramaturgie, 80-Minuten-Show & Bühnenansicht (`⇧⌘F`)
![Setlist-Arbeitsbereich](screenshots/setlist-dark.png)
- Baut aus einer einzigen voll instrumentierten 12-Spur-Idee automatisch ein mehrteiliges Live-Set (*Klassischer Bogen*, *Wellen-Set* über ~1580 Takte oder *80-Minuten-Show für Rytm + Analog Four in 8 Phasen*).
- Prüft die Setlist automatisch auf dramaturgische Schwachstellen (Temposprünge, fehlende Pausen, Stimmkonflikte auf geteilten Rytm-Stimmen `3/4`, `7/8`, `9/10`, `11/12`).
- **Bühnenansicht (`⇧⌘F`)**: Kontraststarke Vollbild-Ansicht mit Taktzähler bis zum Wechsel, konkreten Handgriffen und Vorschau darauf, welche Spuren im nächsten Teil hinzukommen oder pausieren.

### 12. Bibliothek (`⌘0`) — Datenbank, Favoriten & 30-Generationen-Backup
- Verwaltet alle Kits, Patterns, Snapshot-Bänke, Projekte und Setlists mit Tags, Sterne-Bewertung und Favoriten.
- Legt beim Start und Beenden bei Änderungen automatisch rotierende `.pulsrackbackup`-Sicherungen an (die letzten 30 Stände bleiben erhalten; Wiederherstellen ergänzt fehlende Einträge zerstörungsfrei).

### 13. Verlauf (`⌘Y`) — Versions-Chronik & Hardware-Send-Rollback
- Zeigt alle lokalen Zwischenstände sowie das vollständige **Hardware-Sendeprotokoll (`sends.json`)** inklusive Prüfergebnis (`verified`, `restored`, `unverified`) und Ein-Klick-Rollback (`⌥⌘Z`) auf das automatisch angelegte Vorher-Backup.

---

## 4. KI-Co-Pilot & Live-MCP-Server (`pulsrack mcp`)

### Integrierter KI-Co-Pilot (`⌘K`)
![KI-Co-Pilot](screenshots/copilot-dark.png)
Über das Sparkles-Symbol unten links (`⌘K`) öffnest du den eingebauten Live-Dirigenten:
- **Unterstützte Anbieter**: **Google Gemini**, **OpenAI**, **Anthropic Claude** sowie lokale Server via **Ollama / LM Studio** (`http://127.0.0.1:11434`).
- **Schlüssel-Sicherheit**: API-Keys liegen im macOS-Schlüsselbund und werden niemals unverschlüsselt über `http://` an Nicht-Loopback-Server gesendet. *(Die experimentelle Windows-Edition hat keinen Cloud-KI-Anbieter.)*
- **Offline-Dirigent**: Ist kein API-Key hinterlegt oder besteht auf der Bühne kein Internetzugang, übernimmt automatisch die deterministische lokale Musik-Engine (erkennt BPM, Tonart/Skala, Genres wie *Hypnotic Techno*, *Acid/Electro*, *Dub/Dilla*, *Breakbeat/IDM*, *Filter-Breakdown* sowie Set-Generierung).

### Kommandozeile (`pulsrack`) & Model Context Protocol (`pulsrack mcp`)
Die App stellt einen lokalen Steuerkanal bereit (unter macOS als `0600`-Unix-Domain-Socket `~/Library/Application Support/Pulsrack/agent.sock`, unter Windows über `pulsrack-cli.exe mcp` (stdio, kleiner Funktionsumfang)). Externe Agenten wie **Claude Code**, **Claude Desktop**, **Codex** oder eigene Skripte können Pulsrack in Echtzeit steuern:

```bash
# Live-Status als JSON abfragen
pulsrack status --json

# MCP-Server in Claude Code oder OpenAI Codex registrieren (macOS)
claude mcp add --scope user pulsrack -- ~/Applications/Pulsrack.app/Contents/MacOS/Pulsrack mcp
codex mcp add pulsrack -- ~/Applications/Pulsrack.app/Contents/MacOS/Pulsrack mcp

# Unter Windows (PowerShell)
claude mcp add --scope user pulsrack -- "C:\Pfad\zu\pulsrack-cli.exe" mcp
```

Wichtige CLI-/MCP-Befehle (`pulsrack help` zeigt alle Kommandos):

| Befehl | Beschreibung |
| --- | --- |
| `pulsrack status --json` | Aktives Kit, gewählte Spur, BPM, Modus & MIDI-Verbindungsstatus |
| `pulsrack midi discover --json` | Angeschlossene Elektron-Hardware und Firmware-Versionen abfragen |
| `pulsrack tracks update --track 1 --machine "SY Raw" --level 114 --json` | Synthese-Maschine (alle 34 OS-1.70-Engines), Pegel, Mute, Solo, Lock setzen |
| `pulsrack params set --track 1 --page filter --param FRQ --value 84 --json` | Beliebigen Synth-, Sample-, Filter-, Amp-, LFO- oder FX-Parameter live ändern |
| `pulsrack flavor roll --flavor Subs --json` | Musikalischen Kit-Flavor über ungesperrte Spuren würfeln |
| `pulsrack pattern generate --track 9 --pulses 5 --steps 16 --humanize true --json` | Euklidische Sequenz & Dilla-Humanize programmieren |
| `pulsrack snapshots morph --slot-a 1 --slot-b 2 --percent 50 --json` | Zwischen zwei Kit-Snapshots morphen |
| `pulsrack set build --title "Warehouse" --arc waves --json` | Dramaturgisches Live-Set aus der aktuellen Idee generieren |
| `pulsrack archive import --path "~/Downloads/Projekt.syx" --json` | `.syx`, `.arsnd`, `.pulsrackproj` oder `Collider.imazingapp` importieren |

---

## 5. Alle Tastenkürzel auf einen Blick

| Tastenkürzel (macOS) | Aktion |
| --- | --- |
| `⌘1` … `⌘9` (`Ctrl+1` … `Ctrl+9`) | Arbeitsbereiche: Kit, Mixer, Chromatisch, Pattern, Scenes, Live, Projekte, Sound-Pool, Aufnahme |
| `⌘U` / `⌘B` / `⌘0` / `⌘Y` | Plugins, Setlist, Bibliothek, Verlauf |
| `⌘K` (`Ctrl+K`) | KI-Co-Pilot ein-/ausblenden |
| `⇧⌘D` (`Ctrl+Shift+D`) | Dunkel-/Hellmodus umschalten |
| `⇧⌘T` (`Ctrl+Shift+T`) | Rig wechseln: Analog Rytm / Analog Four / Beide |
| `⌘N` / `⌘D` | Neues Kit / Aktives Kit duplizieren |
| `⌘R` / `⌘L` | Aktiven Flavor würfeln / Spur-Sperre umschalten |
| `⇧⌘H` | Dilla-Humanize auf Pattern anwenden |
| `⌘↩` | Aktive Performances dauerhaft ins Kit übernehmen (Commit) |
| `⌥⌘E` | Elektron-Geräte per USB-MIDI erkennen |
| `⌥⌘K` | Pulsrack-Master-Clock ein-/ausschalten |
| `⇧⌘G` / `⇧⌘P` | Kit vom Rytm-Arbeitsspeicher holen / verifiziert an Rytm senden |
| `⌥⌘G` / `⌥⌘P` | Spur-Sound vom Rytm holen / gewählten Sound an Rytm senden |
| `⌥⌘Z` | Letztes Hardware-Senden per Backup zurückholen (Rollback) |
| `⌥⌘B` / `⌥⇧⌘B` / `⌥⌘N` | Klassisches Set / Wellen-Set / 80-Minuten-Show bauen |
| `⇧⌘F` | Vollbild-Bühnenansicht starten |
| `⌥⌘R` / `⌥⌘M` | Mehrspur-Aufnahme starten/stoppen / Auto-Mix öffnen |
| `⌘Z` / `⇧⌘Z` | Widerrufen / Wiederholen |

---

## 6. Unterstützte Dateiformate & Speicherorte

- **`.syx`**: Binäre Elektron-SysEx-Dumps (Analog Rytm OS 1.50–1.72 Kits, 64-Step-Patterns inkl. 72 P-Lock-Lanes, Einzel- & Pool-Sounds, komplette Projekt-Dumps).
- **`.arsnd`**: Elektron Sound-Pool-Presets (Transfer-kompatibel).
- **`.pulsrackproj` / `.pulsrackbackup`**: Vollständige Pulsrack-Projekte und rotierende Bibliotheks-Sicherungen.
- **`.mid`**: Standard-MIDI-Dateien (Import in den Pattern-Sequencer und Export bei Mehrspur-Aufnahmen).
- **`.imazingapp` / `bplist00`**: Direkter Import bestehender Kits, 12-Slot-Snapshot-Bänke, Scenes und Performances aus Marcos Kohlers iPad-App *Collider*.

**Lokale Datenverzeichnisse (Offline-First, keine Cloud-Abhängigkeit):**
- **macOS**: `~/Library/Application Support/Pulsrack/` (Datenbank, `Backups/`, `Bibliotheks-Sicherungen/`, `agent.sock`) sowie `~/Musik/Pulsrack Recordings/`.
- **Windows**: `%APPDATA%\Pulsrack\` (`library.json`, `Backups\`, `settings.json`).

---

## 7. Plattformen: macOS & Windows

Die **macOS-App ist das vollständige Produkt**. Die **Windows-Edition ist ein kleines, experimentelles Begleitprogramm** und keine Portierung der Swift-App. Sie wurde bisher **weder auf echtem Windows noch an echter Hardware getestet** (nur die Go-Tests liefen, auf einem Mac).

| Merkmal | macOS-Edition (`Pulsrack.app` / `.dmg`) | Windows-Edition (`Pulsrack.exe`, experimentell) |
| --- | --- | --- |
| **Technologie** | Natives Swift 6, SwiftUI, SwiftData, CoreMIDI, CoreAudio, AudioToolbox | Eigenes Go-Programm, Oberfläche als Webseite in einem Edge-/Chrome-App-Fenster, MIDI über `winmm.dll` |
| **Größe** | ~13 MB | ~7 MB |
| **„Nur Lesen“ (`MIDIWriteGate`)** | Bytegenau, mit Unit-Tests | Eigene Go-Umsetzung mit Unit-Tests, auf Windows nicht ausgeführt |
| **Kit/Pattern/Sound per SysEx holen und senden** | Ja, verifiziert an Hardware | **Nein.** Der Binär-Codec für Rytm-Dumps fehlt; „Kit senden“ und `.syx`-Import sind gesperrt |
| **Live-Parameter per NRPN** | Ja | Nur wenige unipolare Filter-/Amp-Parameter und Pegel, ungetestet |
| **Kit-Ansicht, Flavors, Morphing, A↔B-Projekte, Setlist** | Vollständig | Vereinfachte Ansichten; Daten nur lokal in Pulsrack-JSON |
| **Sequencer** | 64 Schritte, P-Locks, Bedingungen, Microtiming | Nur 16 Schritte sichtbar, ohne Hardware-Anbindung |
| **Analog Four** | Eigene Arbeitsfläche | Nur Anzeige der Stimmen, kaum Bedienung |
| **KI-Co-Pilot** | Gemini, OpenAI, Claude, Ollama und Offline-Dirigent | Nur der einfache Offline-Dirigent, kein Cloud-Anbieter |
| **`mcp`-Server** | Vollständig (alle CLI-Befehle) | Kleiner Satz von 8 Werkzeugen über stdio |
| **Aufnahme, Plugin-Rack, Auto-Mix, Verlauf mit Rollback** | Ja | Nein |
| **Hardware getestet** | Rytm MKII, Analog Four MKII | Nein |

Wer Pulsrack mit Hardware nutzen will, sollte derzeit die macOS-App verwenden.

---

## 8. Software-Architektur (`Pulsrack` & `PulsrackKit`)

```text
Pulsrack/
├── Package.swift                 # Swift 6.2 Package (macOS 26+), null externe Abhängigkeiten
├── Sources/
│   ├── PulsrackKit/              # Reine Protokoll-, DSP-, Sequencer- & Daten-Engine (100 % testbar ohne UI)
│   │   ├── ElektronIdentity.swift    # Geräte-/OS-Erkennung & bytegenaues MIDIWriteGate ("Nur Lesen")
│   │   ├── ElektronSysEx.swift       # 7-Bit-SysEx-Framing & 14-Bit-Prüfsummen
│   │   ├── RytmDeviceKit.swift       # Binärer OS 1.50–1.72 Kit- & Sound-Codec
│   │   ├── RytmDevicePattern.swift   # Binärer 64-Step-Pattern-Codec inkl. 72 P-Lock-Lanes & Microtiming
│   │   ├── RytmCatalog.swift         # Alle 34 OS-1.70-Maschinen, Parameterbereiche & Spur-Regeln
│   │   ├── RytmMIDIEngine.swift      # CoreMIDI-Actor, 14-Bit-NRPN/CC & gepinnte Async-SysEx-Queue
│   │   ├── VerifiedWrite.swift       # Read -> Backup -> Write -> Double-Readback -> Rollback
│   │   ├── MIDIClock.swift           # 120-ms-Lookahead-HostTime-MIDI-Clock & Transport
│   │   └── ...                       # GeneratorEngine, LiveShow, A4Tools, ColliderArchiveImporter, APIKeys
│   └── Pulsrack/                 # Native macOS SwiftUI-App, CoreAudio-Recorder, AU-Rack & Agent-IPC
│       ├── Agent/                    # CLI & JSON-RPC 2.0 MCP-Server über 0600-Unix-Socket
│       └── ...                       # Alle 13 Arbeitsbereiche, KI-Co-Pilot & Snapshot-Engine
├── Tests/PulsrackKitTests/       # 127 Unit- & Fuzzing-Tests in 6 Test-Suites
├── windows/                      # Experimentelle, reduzierte Windows-Edition (Go, Web-UI, winmm.dll-MIDI, kleiner MCP-Server)
└── docs/                         # Handbuch, Hardware-Matrix, Testprotokolle & Screenshots
```
