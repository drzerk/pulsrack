# Pulsrack

**Pulsrack** is an open-source desktop studio, generative sound-design surface, cross-project librarian, live-show arranger, and **MCP-enabled AI hardware conductor** for the **Elektron Analog Rytm MKI/MKII (OS 1.50–1.72+)** and **Elektron Analog Four MKI/MKII**. The full app is **macOS-only**; a reduced, **experimental Windows edition** is included (see below).

> **Ausführliches deutsches Handbuch:** Eine vollständige Schritt-für-Schritt-Anleitung aller 13 Arbeitsbereiche, Hardware-Einstellungen und Tastenkürzel findest du in **[`docs/HANDBUCH.md`](docs/HANDBUCH.md)**.

![Pulsrack Kit & 6-Block Voice Editor](docs/screenshots/kit-dark.png)

---

## Downloads (macOS & Windows)

Pre-built binaries are available on the **[GitHub Releases](https://github.com/drzerk/pulsrack/releases)** page. The macOS app is the complete product; the Windows edition is a small experimental companion:

| Platform | Package | Architecture & Runtime |
| --- | --- | --- |
| **macOS** | `Pulsrack-v0.1.0-macOS.dmg` / `Pulsrack-v0.1.0-macOS.zip` | Native **Swift 6 + SwiftUI + SwiftData + CoreMIDI + CoreAudio + AudioToolbox** (`~13 MB`, zero external dependencies) |
| **Windows 10 / 11 (x64)** — *experimental* | `Pulsrack-v0.1.0-Windows-x64.zip` (`Pulsrack.exe` + `pulsrack-cli.exe`) | Separate, reduced Go program with a browser-based UI shown in an Edge/Chrome app window (`~7 MB`). **Not yet tested on real Windows or real hardware.** It has no SysEx kit/pattern dump support, no recorder, no plugin rack, and only a 16-step view in v0.1.0. The local v0.3.0 source adds 64 steps, a guided tour, local Four editing, backups, undo, partial Rytm working-memory SysEx, WAV capture, a browser WASM effects rack and optional cloud suggestions. See [`windows/README-Windows.md`](windows/README-Windows.md). |

---

## Visual Tour

| 64-Step Euclidean & Dilla Sequencer (`⌘4`) | 12-Channel Mixer & Triple 2D XY Vector Pads (`⌘2`) |
| --- | --- |
| ![Pattern Workspace](docs/screenshots/pattern-dark.png) | ![Mixer & XY Pads](docs/screenshots/mixer-dark.png) |

| 12 Scenes & 12 Performance Macros (`⌘5`) | Live Matrix (`A01–H16`) & Stage Controls (`⌘6`) |
| --- | --- |
| ![Scenes & Performances](docs/screenshots/scenes-dark.png) | ![Live Performance Matrix](docs/screenshots/live-dark.png) |

| `A↔B` Cross-Project Librarian (`⌘7`) | 5-Octave Chromatic Grid (`⌘3`) |
| --- | --- |
| ![Cross-Project Librarian](docs/screenshots/projects-dark.png) | ![Chromatic Grid](docs/screenshots/chromatic-dark.png) |

| Embedded AI Live Co-Pilot (`⌘K`) | Live Setlist & Dramaturgy Review (`⌘B`) |
| --- | --- |
| ![AI Live Co-Pilot](docs/screenshots/copilot-dark.png) | ![Setlist & Live Show](docs/screenshots/setlist-dark.png) |

*(Pulsrack supports instant Light, Dark, and System appearance switching via `⇧⌘D` / `Ctrl+Shift+D`: see [`docs/screenshots/kit-light.png`](docs/screenshots/kit-light.png).)*

---

## Core Capabilities

### 1. Hardware-First Safety (`Nur Lesen` & Byte-Verified SysEx Transfers)
- **Strict Read-Only Gate (`MIDIWriteGate`)**: On every launch, **Nur Lesen** (*Read-Only*) is active. `MIDIWriteGate` performs byte-exact validation so only non-destructive device identity (`0x01`/`0x02`) and dump read requests can leave the computer until you deliberately unlock writing in the UI.
- **Read → Backup → Conflict Check → Write → Double Readback**: Before sending a Kit, Pattern, or Sound to the Analog Rytm workbuffer, Pulsrack reads the current hardware state, writes a timestamped `.syx` backup, alerts you if knobs were changed on the device since the last pull, verifies the new state byte-for-byte, and records every transfer in **History (`⌘Y`)** with one-click rollback (`⌥⌘Z`).

### 2. Analog Rytm MKI / MKII (OS 1.70+ — All 34 Synthesis Machines)
- **Simultaneous 6-Block Voice Editor (`⌘1`)**: Edit `TRG`, `SYN` (all 34 OS 1.70 synthesis engines including `SY Raw`, `SY Chip`, `HH Lab`, `BD Acoustic`, `SD Acoustic`, and `SY Dual VCO` with per-track hardware allow-lists), `SMP`, `FLT`, `AMP`, and `LFO` on one unified screen—plus `MFX` (Delay, Reverb, Distortion, Compressor, FX LFO) and `MOD` (Velocity & Aftertouch matrices).
- **Musical Kit Flavors & Granular Locks**: Roll heuristic *Flavors* (*Subs*, *Tonal*, *Snap*, *Dark*, *Dirty*, *Sparkle*) with Parameter, Page, Track, and Per-Pad Locks plus a Master Filter Resonance safety ceiling.
- **12-Slot Snapshot Morphing, 12 Scenes & 12 Performances (`⌘5`)**: Continuous A↔B Kit Snapshot interpolation and **Commit to Kit (`⌘↩`)** to bake live macro offsets permanently into your base Kit.
- **64-Step Euclidean & Algorithmic Sequencer (`⌘4`)**: Polymetric per-track step lengths (`1–64`), speed multipliers, Bjorklund Euclidean generator, genre groove templates, *Dilla Humanize* (`⇧⌘H`), Trig Conditions (`TRC`), and up to **72 binary P-Lock lanes**.
- **12-Channel Console, Triple XY Vector Pads & Auto-Mix (`⌘2`)**: Live audio input meters, CoreAudio LUFS loudness balancing (`⌥⌘M`), and multi-track `Filter`, `Drive`, and `FX` vector pads.

### 3. Analog Four MKI / MKII Synth Deck (`⇧⌘T`)
- Four analog synth voices (`OSC1`, `OSC2`, Dual Filter `FILT`, `AMP`, `ENV`, `ARP/LFO`) + `FX` & `CV`, harmonic sound recipes (*Acid 303*, *Dub Chords*, *Sub Bass*, *Berlin Lead*, *Warm Pad*, *FM Pluck*), 12 snapshots, and scale-locked accompaniment synced to Pulsrack's master clock.

### 4. `A↔B` Cross-Project Librarian (`⌘7`), Sound Pool (`⌘8`), Setlists (`⌘B`) & AU Rack (`⌘U`)
- **Conflict-Free Project Merging**: Open **Project A** and **Project B** (`A01–H16`) side by side and copy/move Pattern slots **together with their linked Rytm & Analog Four Kits** without breaking other patterns that share a Kit.
- **Broad File Compatibility**: `.syx` (OS 1.50–1.72 Kits, Patterns, Sounds, full Project dumps), `.arsnd` Sound Pool presets, `.mid` clips, `.pulsrackproj`, rotating 30-generation `.pulsrackbackup` snapshots, and legacy iPad *Collider* (`.imazingapp` / `bplist00`) archives.
- **80-Minute Dual-Rig Live Show & Stage View (`⇧⌘F`)**: Automatically expands one 12-track idea into a multi-phase live arc with dramaturgy checks and bar countdowns.
- **Out-of-Process Audio Unit Rack & Stem Recorder** *(macOS)*: Host `AUv2`/`AUv3` instruments & dual FX per drum channel (`⌘U`) and record multi-channel WAV stems + `MIDI.mid` (`⌘9`).

### 5. Embedded AI Co-Pilot (`⌘K`) & Live MCP Server (`pulsrack mcp`)
- **Multi-Provider + Offline Stage Engine**: Supports **Google Gemini**, **OpenAI**, **Anthropic Claude**, and local **Ollama / LM Studio** (`http://127.0.0.1:11434`), with API keys stored in the macOS Keychain (and HTTPS enforced for non-loopback hosts) plus a zero-latency deterministic **Offline Live Conductor**.
- **CLI & JSON-RPC 2.0 MCP Server**: Drive the live studio from Claude Code, Claude Desktop, OpenAI Codex, or shell scripts via `pulsrack` (macOS `0600` Unix socket) or `pulsrack-cli.exe mcp` (Windows stdio).

---

## Hardware Quickstart (Analog Rytm & Analog Four)

1. On your **Analog Rytm** and **Analog Four**, open `GLOBAL > MIDI CONFIG`:
   - **`USB CONFIG`**: `USB MIDI` or `USB AUDIO/MIDI` *(close Elektron Transfer and Overbridge editor windows during SysEx transfers)*.
   - **`PORT CONFIG`**: `INPUT FROM` = `USB`, `OUTPUT TO` = `USB`, `OUTPUT CH` = `TRK CH`, `PARAM OUTPUT` = `NRPN`, `RECEIVE NOTES` = `ON`, `RECEIVE CC/NRPN` = `ON`.
   - **`SYNC`** *(when Pulsrack acts as master clock via `⌥⌘K`)*: `CLOCK RECEIVE` = `ON`, `TRANSPORT RECEIVE` = `ON`, `PRG CH RECEIVE` = `ON`, `CLOCK SEND` = `OFF`, `TRANSPORT SEND` = `OFF`.
2. In **Pulsrack**, keep **Nur Lesen** (*Read-Only*) enabled and run **Geräte > Geräte erkennen (`⌥⌘E`)** (or `pulsrack midi discover`).
3. Click **Anschlüsse übernehmen** and pull your active hardware Kit non-destructively via **Kit vom Rytm holen (`⇧⌘G`)**.

---

## Hardware Verification Status

Verified against real Elektron hardware (full logs in [`docs/HARDWARE_DISCOVERY.md`](docs/HARDWARE_DISCOVERY.md) and [`docs/HARDWARE_CAPABILITY_MATRIX.md`](docs/HARDWARE_CAPABILITY_MATRIX.md)):

| Capability | Status |
| --- | --- |
| Byte-exact `MIDIWriteGate` Read-Only (`Nur Lesen`) isolation | Unit tests (macOS; Windows edition has its own port of the gate, unit-tested but not run on Windows) + Self-test |
| Device identity & firmware discovery on **Analog Four MKII** (OS 1.55B) | **Verified on hardware** |
| Device identity & firmware discovery on **Analog Rytm MKII** (OS 1.72) | **Verified on hardware** |
| Pull & decode live Kit and 14,988-byte Pattern (with 30 P-Locks) from Rytm RAM | **Verified on hardware** |
| Backup → Write → Byte-identical Readback & Rollback of Kit & Pattern on Rytm RAM | **Verified on hardware** |
| 120 BPM MIDI Clock, Start/Stop Transport & Program Change (`A01–H16`) | **Verified on hardware** |

---

## Building & Testing from Source

### macOS (Swift 6.2+, macOS 26+)

```bash
# Build release bundle, compile Liquid Glass icon, sign with entitlements,
# install ~/Applications/Pulsrack.app, and symlink ~/.local/bin/pulsrack:
./build.sh --open

# Run all 127 PulsrackKit unit & fuzz tests:
swift test --scratch-path ~/Library/Developer/Pulsrack/test-build

# Run live end-to-end self-test against an isolated /tmp database:
./tools/selftest.sh

# Verify 4-pt layout grid rules:
./tools/grid-lint.sh
```

### Windows (experimental edition; Go 1.24+, zero external dependencies)

```powershell
cd windows
go test -v ./...

# Build standalone desktop GUI executable (Pulsrack.exe) and CLI/MCP binary (pulsrack-cli.exe):
go build -ldflags="-s -w -H windowsgui" -o Pulsrack.exe .
go build -ldflags="-s -w" -o pulsrack-cli.exe .
```

---

## CLI & MCP Server Registration

```bash
# macOS — Claude Code / OpenAI Codex
claude mcp add --scope user pulsrack -- ~/Applications/Pulsrack.app/Contents/MacOS/Pulsrack mcp
codex mcp add pulsrack -- ~/Applications/Pulsrack.app/Contents/MacOS/Pulsrack mcp

# Windows (PowerShell)
claude mcp add --scope user pulsrack -- "C:\Path\To\pulsrack-cli.exe" mcp
```

Or add to `claude_desktop_config.json` / `mcp_config.json`:

```json
{
  "mcpServers": {
    "pulsrack": {
      "command": "/Users/<you>/Applications/Pulsrack.app/Contents/MacOS/Pulsrack",
      "args": ["mcp"]
    }
  }
}
```

Run `pulsrack help` (or see [`docs/HANDBUCH.md`](docs/HANDBUCH.md) and [`.claude/skills/pulsrack/SKILL.md`](.claude/skills/pulsrack/SKILL.md)) for all 20+ commands and MCP resources.

---

## Documentation Index

- **[`docs/HANDBUCH.md`](docs/HANDBUCH.md)** — Ausführliches deutsches Benutzer-, Workflow-, Tastenkürzel- & Architektur-Handbuch
- **[`site/`](site/index.html)** — Interactive 3D showcase website (Three.js + Web Audio drum preview), self-contained for **Cloudflare Pages** (`npx wrangler pages deploy site --project-name pulsrack-site`)
- **[`docs/HARDWARE_CAPABILITY_MATRIX.md`](docs/HARDWARE_CAPABILITY_MATRIX.md)** — Complete MIDI CC/NRPN & SysEx capability matrix for Rytm & Analog Four
- **[`docs/HARDWARE_DISCOVERY.md`](docs/HARDWARE_DISCOVERY.md)** — Real-hardware verification protocols & setup checklist
- **[`docs/MIDI_PROTOCOL.md`](docs/MIDI_PROTOCOL.md)** — Master clock, transport, channel mapping, and `Nur Lesen` specification
- **[`docs/PERFORMANCE_GUIDE.md`](docs/PERFORMANCE_GUIDE.md)** — 80-minute live show dramaturgy and dual-rig stage guide
- **[`windows/README-Windows.md`](windows/README-Windows.md)** — Windows edition setup, `winmm.dll` MIDI configuration, and MCP usage

---

## Disclaimer & License

Released under the [MIT License](LICENSE).

*Elektron, Analog Rytm, Analog Four, and Overbridge are trademarks of Elektron Music Machines MAV AB. Collider is by Marcos Kohler. Pulsrack is an independent open-source project and is not affiliated with or endorsed by Elektron Music Machines MAV AB.*
