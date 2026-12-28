# Pulsrack für Windows (x64)

Eigenständige Windows-10/11-Edition von **Pulsrack** für **Elektron Analog Rytm MKI/MKII (OS 1.70+)** und **Elektron Analog Four MKI/MKII**.

## Enthaltene Programme

- **`Pulsrack.exe`** — Desktop-Studio-Oberfläche (öffnet ein natives App-Fenster ohne Konsolenfenster, nutzt direkt `winmm.dll` für Windows-USB/DIN-MIDI und speichert Einstellungen & Backups lokal unter `%APPDATA%\Pulsrack`).
- **`pulsrack-cli.exe`** — Kommandozeilen-Steuerung (`pulsrack-cli.exe status`) und vollwertiger **JSON-RPC 2.0 MCP-Server** (`pulsrack-cli.exe mcp`) für Claude Desktop, Claude Code, Codex und Skripte.

## Schnellstart unter Windows

1. Entpacke `Pulsrack-v0.1.0-Windows-x64.zip` in einen beliebigen Ordner.
2. Schließe deinen Analog Rytm / Analog Four per USB an (`GLOBAL > MIDI CONFIG > USB CONFIG = USB MIDI`).
3. Starte **`Pulsrack.exe`** per Doppelklick.
4. **Hardware-Schutz („Nur Lesen“)**: Oben rechts startet Pulsrack immer im geschützten Modus **`🔒 Nur Lesen`**. Wähle deinen Elektron-MIDI-Port oben aus; erst wenn du bewusst auf **`Nur Lesen`** klickst, sendet Pulsrack Live-NRPN/CCs und SysEx-Dumps (mit automatischem `.syx`-Vorher-Backup in `%APPDATA%\Pulsrack\Backups\`).

## MCP-Server registrieren (PowerShell)

```powershell
claude mcp add --scope user pulsrack -- "C:\Pfad\zu\pulsrack-cli.exe" mcp
codex mcp add pulsrack -- "C:\Pfad\zu\pulsrack-cli.exe" mcp
```
