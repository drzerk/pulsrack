# Pulsrack für Windows (x64) — experimentell

**Version 0.3.0** für Windows 10 und 11 x64. Die Go-Tests und die browserbasierte Oberfläche wurden auf macOS mit simuliertem MIDI geprüft. Der Windows-Betrieb und echte Geräte sind noch ungetestet.

## Start und Einführung

1. ZIP entpacken und `Pulsrack.exe` starten. Die EXE ist unsigniert. Die Oberfläche läuft lokal in Edge oder Chrome.
2. Beim ersten Start öffnet sich die Einführung mit 17 Kapiteln. Über das Kapitelmenü kannst du direkt zu einer Funktion springen. Beim Schließen während der Tour bleibt der aktuelle Abschnitt gespeichert.
3. „Fertig“, „Überspringen“ oder Escape schließen die Tour dauerhaft. „Hilfe · Tour“ startet sie erneut. Die Tour verändert keine Musikdaten. Eigene Eingaben speichern sich automatisch.

## Arbeitsablauf

- **Kit** mit zwölf Spuren, Maschinen, Flavors, sechs Parameterseiten und zwölf Snapshot-Plätzen. Zwei Plätze wählen und dazwischen morphen.
- **Mixer** mit Mute, Solo für die Vorschau, Master-FX, XY-Pads und einem pegelbasierten Auto-Mix nach Spurrolle. Keine Audioanalyse.
- **Pattern** mit vier Seiten à 16 Schritten, individuellen Spurlängen, Euklid, Swing und Humanize. Shift + Klick wählt einen Schritt. Bearbeite Velocity, Ton, Microtiming, Akzent, Bedingungen sowie Cutoff und Volume pro Schritt. −1 löscht einen Lock.
- **Rhythmus hören** spielt synthetische Testtöne im Browser ohne MIDI-Ausgabe. Keine Emulation der Elektron-Klänge. Der Seitenwechsel stoppt die Wiedergabe.
- **Four** mit vier Stimmen und acht lokalen Reglern pro Stimme.
- **A↔B** mit jeweils 128 Plätzen für Kit, Pattern und Four. **Setlist** mit sechs oder acht Phasen zum einzelnen Laden.
- **Verlauf** mit Strg+Z und Strg+Y für bis zu 24 lokale Änderungen pro Sitzung. Hardwareänderungen bleiben bestehen. „Alles sichern“ schreibt den Studio-Stand einschließlich beider Projekte, Setlist, Snapshots und Bibliothek nach `%APPDATA%\Pulsrack\Backups`. Dortige Sicherungen kannst du im Verlauf wiederherstellen.
- **Bibliothek** für Rytm-Kits. Projektdateien (.pulsrackproj) enthalten das aktive Trio aus Kit, Pattern und Four. Die App speichert das Studio in `%APPDATA%\Pulsrack\library.json`. Nur eine Instanz gleichzeitig bearbeiten, auch bei CLI-Nutzung.
- **Co-Pilot** mit lokalen Regeln, etwa für Acid, Dub und Set. Die Offline-Taste arbeitet ohne Netzwerk.

## Rytm · SysEx

1. Schließe andere MIDI-Programme, die denselben Anschluss exklusiv verwenden. Wähle oben den Rytm-Ausgang und unter „9 · Rytm“ den zugehörigen Eingang. Verwende nur ein gleichnamiges Gerät gleichzeitig.
2. Kit, Pattern oder Sound auswählen. Für Sounds vorher im Kit die Zielspur wählen. „Vom Rytm holen“ lädt den aktuellen Arbeitsspeicher lokal. „Nur Lesen“ bleibt beim Bearbeiten eingeschaltet.
3. Bearbeite die Werte. Erst anschließend bei Bedarf entsperren. Bei offenem Schloss gehen Pegel und ausgewählte Filter- und Amp-Regler sofort per MIDI an den Ausgang. Diese direkten Reglerbewegungen haben kein SysEx-Backup.
4. Zum Übertragen „Änderungen senden“ bestätigen. Pulsrack liest vor dem Schreiben erneut und bricht bei verändertem Stand ab. Das Original landet unter `%APPDATA%\Pulsrack\Backups` als .syx. Nur der Arbeitsspeicher wird beschrieben. Danach folgt ein Bytevergleich mit dem erneut abgerufenen Stand. Die Freigabe endet nach dem Versuch.
5. Bei „Unbestätigt“ ist der Gerätestand unklar. Erneut holen und prüfen. Für eine Rückkehr zum gesicherten Stand das passende Objekt holen, entsperren und im Übertragungsverlauf die Sicherung auswählen. Auch diese Übertragung wird gesichert und geprüft. Ein lokales Undo ändert keine Hardware.

**Dateien.** Einzeldumps und einzelne Objekte aus Projektdumps bis 8 MiB lassen sich im Rytm-Bereich laden. Die Quelldatei bleibt unverändert. Zwischen den Vorlagen für Geräte- und Dateiexport unterscheiden. Für einen Export muss die jeweilige Vorlage in der aktuellen Sitzung verfügbar sein. JSON-Projekte enthalten keine Rohdumps.

**Bearbeitungsumfang.** Unterstützt werden die Rytm-Layouts mit 2610/2682 Kit-Bytes, 162/168 Sound-Bytes und 13101/13205 Pattern-Bytes. Kit und Sound übertragen Filter ATK, SUS, DEC, REL, FRQ, RES und Amp ATK, HLD, DEC, OVR, DEL, REV, VOL. Kit zusätzlich Spurpegel. Gesperrte Kit-Spuren werden ausgelassen. Maschinenwahl und Synthese werden nicht geschrieben. Pattern unterstützen Trigger, Akzent, Ton, Velocity, Microtiming, die im Editor angebotenen Bedingungen, Spurlängen, Tempo und Swing. Geräte-Locks bleiben im Original erhalten. Lokale Cutoff- und Volume-Locks wirken in der Vorschau. Kein Four-SysEx.

## Audio · Rack

- „Eingang öffnen“ fordert die Browser-Freigabe an. Nach der ersten Freigabe den Eingang schließen und das Interface aus der Liste wählen. Der Browser muss das Gerät als Eingang bereitstellen. Mono wird auf beide Kanäle gelegt.
- Monitoring startet stumm. Für Monitoring Kopfhörer verwenden. Bis zu acht Inserts mit Bypass und Reihenfolge. Hochpass, Tiefpass, Gain, Kompressor und Sättigung sind eingebaut.
- „+ WASM-Plugin“ lädt eine lokale Datei bis 1 MiB. Nur vertrauenswürdige Module verwenden. Beispiel im Ordner examples. Trim multipliziert das Signal mit dem Reglerwert von 0 bis 1. Das Modul braucht keine Importe und exportiert process(sample, amount, sampleRate) mit drei f32-Argumenten und f32-Ergebnis, je Kanal eine eigene Instanz. Keine VST3- oder AU-Unterstützung.
- „Aufnahme“ erfasst den Eingang hinter dem Rack. „Stopp“ und anschließend „WAV speichern“ wählen. Stereo-PCM, 16 Bit, maximal 256 MiB pro Take. Ein Seitenwechsel stoppt die Aufnahme. Der letzte Take und das Rack bleiben nur während der Sitzung verfügbar. Keine interne Aufnahme der Rhythmusvorschau.

## Optionaler Cloud-Co-Pilot

Unter Co-Pilot die Aufgabe eintragen, „Cloud · OpenAI“ aufklappen, ein für Chat Completions mit JSON-Modus geeignetes Modell und einen eigenen API-Key eintragen. „Cloud-Vorschlag anfordern“ sendet die Aufgabe, die Modellwahl und die feste Formatanweisung mit API-Authentifizierung an OpenAI. API-Kosten möglich. Pulsrack speichert den Schlüssel nicht. Audiodaten und Projekte werden nicht mitgeschickt. Erst „Tempo und Rhythmus lokal übernehmen“ ersetzt den Rhythmus der vorgeschlagenen Spur und ändert das Tempo. Kein automatischer MIDI-Versand.

## MCP-Server (PowerShell)

```powershell
claude mcp add --scope user pulsrack -- "C:\Pfad\zu\pulsrack-cli.exe" mcp
codex mcp add pulsrack -- "C:\Pfad\zu\pulsrack-cli.exe" mcp
```
