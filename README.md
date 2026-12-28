# Pulsrack

**Pulsrack** is a native macOS SwiftUI live-performance, generative sound-design, librarian, Audio Unit rack, and hardware-verified SysEx studio for the **Elektron Analog Rytm MKI/MKII (OS 1.70+)** and **Elektron Analog Four MKI/MKII**.

Built with zero external dependencies in **Swift 6**, **SwiftUI**, **SwiftData**, **CoreMIDI**, and **AudioToolbox**—with a built-in Unix-socket CLI (`pulsrack`) and **JSON-RPC 2.0 MCP Server** (`pulsrack mcp`).

---

## Highlights

### 1. Hardware-First Safety ("Nur Lesen" & Verified SysEx Send)
- **Read-Only Hardware Gate (`Nur Lesen`)**: Pulsrack starts with its `MIDIWriteGate` locked—only device identity and non-destructive read requests can reach connected hardware until you explicitly unlock writing in the UI.
- **Backup, Conflict Check & Verified Readback**: Before writing a Kit, Pattern, or Sound to the Analog Rytm workbuffer, Pulsrack reads the live hardware state, saves an automatic `.syx` backup, warns if someone turned knobs on the hardware since the last pull, verifies the written dump by reading it back byte-for-byte, and records every transfer in **History** with one-click rollback.

### 2. Analog Rytm MKI / MKII (OS 1.70+ — All 34 Synthesis Machines)
- **Simultaneous 6-Block Voice Editor**: Edit `TRG`, `SYN` (including OS 1.70 `SY Raw`, `SY Chip`, `HH Lab`, `BD Acoustic`, `SD Acoustic`, and `SY Dual VCO`), `SMP`, `FLT`, `AMP`, and `LFO` on one screen without hardware menu-diving.
- **Heuristic Flavors & Locks**: Roll musical *Kit Flavors* (*Subs*, *Tonal*, *Snap*, *Dark*, *Dirty*, *Sparkle*) with granular Parameter, Page, Track, and Per-Pad Locks plus a Filter Resonance safety cap.
- **12-Slot Snapshots, Scenes & Performances**: Continuous A↔B Kit Snapshot morphing, 12 Scene pads, 12 Performance macros, and **Commit to Kit** (bakes live macro offsets permanently into the base Kit).
- **64-Step Euclidean & Algorithmic Sequencer**: 32/64-step circular LED matrix, Bjorklund Euclidean generator, genre grooves, *Dilla Humanize* microtiming, step P-Locks, and Trig Conditions (`TRC`).
- **12-Channel Console & Triple 2D XY Pads**: Dedicated `Filter`, `Drive`, and `FX` vector pads, live audio input meters, and `AutoMix` level balancing.

### 3. Analog Four MKI / MKII Dedicated Synth Workspace
- Four analog synth voice strips (`OSC1`, `OSC2`, Dual Ladder/Multimode `FILT`, `AMP`, `ENV`, `ARP/LFO`) plus `FX` and `CV` tracks.
- Harmonic recipes (*Acid 303*, *Dub Chords*, *Sub Bass*, *Berlin Lead*, *Warm Pad*, *FM Pluck*), snapshot morphing, modulation matrix, and scale-locked live sequencing synchronized with the Rytm.

### 4. Cross-Project `A↔B` Librarian, Setlists & Audio Unit Rack
- **Conflict-Free Cross-Project Transfer**: Open **Project A** and **Project B** (`A01–H16`) side by side and copy or move Patterns **together with their linked Rytm & Analog Four Kits** without corrupting shared Kits.
- **Broad Format Support**: Import and export `.syx` dumps, `.arsnd` Sound Pool presets, `.mid` drum/synth clips, `.pulsrackproj` projects, full library backups, and legacy *Collider* (`.imazingapp` / `NSKeyedArchiver`) archives.
- **Live Show & AUv3/AU Plugin Rack**: Generate multi-part live sets (`LiveArc`), host macOS Audio Unit instruments and effects per channel, and record audio/MIDI takes.

### 5. Integrated AI Co-Pilot & Live MCP Server (`pulsrack mcp`)
- **In-App AI Co-Pilot**: Supports **Google Gemini**, **OpenAI**, **Anthropic Claude**, and local **Ollama / LM Studio** endpoints (API keys stored in the macOS Keychain, plus an offline deterministic Live Conductor).
- **CLI & MCP Server**: Every UI action is exposed over a private `0600` Unix socket (`~/Library/Application Support/Pulsrack/agent.sock`) via `~/.local/bin/pulsrack` and `pulsrack mcp`.

---

## Hardware Verification Status

Documented in [`docs/HARDWARE_DISCOVERY.md`](docs/HARDWARE_DISCOVERY.md) and [`docs/HARDWARE_CAPABILITY_MATRIX.md`](docs/HARDWARE_CAPABILITY_MATRIX.md):

| Capability | Verification |
| --- | --- |
| `MIDIWriteGate` Read-Only (`Nur Lesen`) isolation | Unit tests + Self-test |
| Device identity & OS discovery on **Analog Four MKII** (OS 1.55B) | Verified on hardware |
| Device identity & OS discovery on **Analog Rytm MKII** (OS 1.72) | Verified on hardware |
| Pull & decode live Kit and 14,988-byte Pattern (with P-Locks) from Rytm RAM | Verified on hardware |
| Backup → Write → Byte-identical Readback verification of Kit & Pattern on Rytm RAM | Verified on hardware |
| MIDI Clock, Start/Stop Transport & Program Change (`A01–H16`) | Verified on hardware |

---

## Requirements & Build

- **macOS 26.0+** and **Swift 6.2+** (no Xcode project or external packages required).

```bash
# Build release bundle, compile Liquid Glass icon, sign, install ~/Applications/Pulsrack.app,
# link ~/.local/bin/pulsrack, and launch:
./build.sh --open

# Run PulsrackKit unit tests:
swift test --scratch-path ~/Library/Developer/Pulsrack/test-build

# Run live end-to-end self-test on an isolated /tmp database (never touches user data):
./tools/selftest.sh

# Check 4-pt UI layout grid:
./tools/grid-lint.sh
```

---

## CLI & MCP Server Usage

```bash
# Inspect live studio state
~/.local/bin/pulsrack status --json

# Register as an MCP server for Claude Code or OpenAI Codex
claude mcp add --scope user pulsrack -- ~/Applications/Pulsrack.app/Contents/MacOS/Pulsrack mcp
codex mcp add pulsrack -- ~/Applications/Pulsrack.app/Contents/MacOS/Pulsrack mcp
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

Run `pulsrack help` (or see [`.claude/skills/pulsrack/SKILL.md`](.claude/skills/pulsrack/SKILL.md)) for the full command and tool reference.

---

## Documentation

- [`docs/HARDWARE_CAPABILITY_MATRIX.md`](docs/HARDWARE_CAPABILITY_MATRIX.md) — Supported MIDI CC/NRPN & SysEx capabilities per instrument
- [`docs/HARDWARE_DISCOVERY.md`](docs/HARDWARE_DISCOVERY.md) — Real-hardware verification log & setup checklist
- [`docs/MIDI_PROTOCOL.md`](docs/MIDI_PROTOCOL.md) — Clock, transport, channel, and SysEx notes
- [`docs/PERFORMANCE_GUIDE.md`](docs/PERFORMANCE_GUIDE.md) — Live-act arrangement and dual-rig workflow guide

---

## Disclaimer & License

Released under the [MIT License](LICENSE).

*Elektron, Analog Rytm, Analog Four, and Overbridge are trademarks of Elektron Music Machines MAV AB. Collider is by Marcos Kohler. Pulsrack is an independent open-source project and is not affiliated with or endorsed by Elektron Music Machines MAV AB.*
