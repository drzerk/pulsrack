# Pulsrack für Windows (x64) — experimentell

> **Stand v0.1.0:** Dies ist ein kleines, **experimentelles** Begleitprogramm und **keine Portierung** der macOS-App. Es wurde bisher **nicht auf echtem Windows und nicht an echter Elektron-Hardware getestet** (nur die Go-Unit-Tests liefen, auf einem Mac). Für die Arbeit mit Hardware nutze bitte die macOS-App.

## Was es kann
- Oberfläche als Webseite in einem Edge-/Chrome-App-Fenster (lokaler Server auf `127.0.0.1`, mit Zufalls-Token): Kit-Ansicht mit Maschinenwahl, Flavors und Snapshot-Morphing, Mixer mit XY-Pads, 16 sichtbare Schritte pro Spur, einfache Analog-Four-Anzeige, A↔B-Projektplätze, Setlist-Generator, Offline-Dirigent.
- **„Nur Lesen“**: Beim Start aktiv. Das Gate lässt nur exakte Leseanfragen durch (Go-Port von `MIDIWriteGate`).
- Live-Senden über `winmm.dll`, nur wenn „Nur Lesen“ aus ist: Spurpegel und einige **unipolare** Filter- und Amp-Parameter per NRPN (`FLT ATK/DEC/SUS/REL/FRQ/RES`, `AMP ATK/HLD/DEC/OVR/DEL/REV/VOL`). Alles andere wird nur in Pulsrack geändert, und die Statusleiste sagt das.
- Speichert Projekte als `.pulsrackproj` (JSON) unter `%APPDATA%\Pulsrack`.
- `pulsrack-cli.exe mcp`: kleiner MCP-Server über stdio mit 8 Werkzeugen.

## Was es (noch) nicht kann
- **Keine Rytm-Binärdumps**: weder Kit/Pattern/Sound holen noch senden. „Kit senden“ ist gesperrt, `.syx`-Import wird abgelehnt (statt falsch gelesen).
- Keine Aufnahme, kein Plugin-Rack, kein Auto-Mix, kein Verlauf mit Rollback, keine Cloud-KI.
- Sequencer ohne P-Locks, Bedingungen und Microtiming; Analog Four nur zur Ansicht.

## Start
1. `Pulsrack-v0.1.0-Windows-x64.zip` entpacken.
2. `Pulsrack.exe` starten. Windows SmartScreen warnt, weil die Datei nicht signiert ist.
3. Elektron-Anschluss oben wählen. „Nur Lesen“ bleibt an, solange du nur schauen willst.

## MCP-Server (PowerShell)

```powershell
claude mcp add --scope user pulsrack -- "C:\Pfad\zu\pulsrack-cli.exe" mcp
codex mcp add pulsrack -- "C:\Pfad\zu\pulsrack-cli.exe" mcp
```
