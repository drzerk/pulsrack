---
name: pulsrack
description: Drive the Pulsrack Analog Rytm MK1/MK2 (OS 1.70) macOS studio app from the shell (`pulsrack`) or via MCP (`pulsrack mcp`): inspect and sculpt Kits across all 34 OS 1.70 machines, roll Flavors, morph 12-slot Snapshots, program 64-step Euclidean & Dilla patterns, manage Scenes/Performances, import .imazingapp/.syx files, and stream CoreMIDI NRPN/SysEx.
---

# Pulsrack CLI & MCP Server

`pulsrack` controls the live `Pulsrack.app` window over a private Unix socket (`~/Library/Application Support/Pulsrack/agent.sock`). Every change updates the Rytm MKII faceplate UI and CoreMIDI output immediately.

## MCP Server Registration

```bash
# Claude Code
claude mcp add --scope user pulsrack -- ~/Applications/Pulsrack.app/Contents/MacOS/Pulsrack mcp

# OpenAI Codex
codex mcp add pulsrack -- ~/Applications/Pulsrack.app/Contents/MacOS/Pulsrack mcp
```

Or in `claude_desktop_config.json` / `mcp_config.json`:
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

## Rules

- Always pass `--json` in shell scripts and read the single JSON object on stdout.
- Destructive commands (`kits delete`, `midi sync --push`, `midi sync --export-syx`) preview changes first; add `--yes` after user confirmation.
- Isolate experiments from real studio data by prefixing `APP_STORE=/tmp/pulsrack-test.store`.

- Pulsrack starts in read-only mode ("Nur Lesen"): nothing but read requests reaches a device. Only the user can turn it off, in the app. Do not work around it.
- `pulsrack midi discover`, then `pulsrack midi status --json`, shows which Elektron devices answered and their OS version.

- `pulsrack transport status --json` reads; `pulsrack transport set` (tempo, play/stop/continue, `--pattern A01..H16`) moves real hardware, so run it only when the user asks.

- `pulsrack set build --arc show --minutes 80` builds the set for both instruments (see `docs/PERFORMANCE_GUIDE.md`).

## Main Commands

| Command | Does |
| --- | --- |
| `pulsrack status --json` | Live Kit, selected Track, Machine, BPM, Deck, Pad Mode, MIDI state |
| `pulsrack tracks update --track 1 --machine "SY Raw" --json` | Switch any Track across valid OS 1.70 synthesis engines |
| `pulsrack params set --track 1 --page filter --param FRQ --value 84 --json` | Adjust any Synth/Sample/Filter/Amp/LFO/FX parameter live |
| `pulsrack flavor roll --flavor Subs --json` | Roll a heuristic Flavor across unlocked voices |
| `pulsrack pattern generate --track 9 --pulses 5 --steps 16 --humanize true --json` | Generate Euclidean trigs & Dilla Humanize feel |
| `pulsrack set build --title "Warehouse" [--arc waves] --json` | A new setlist that takes the current Kit and Pattern through a whole live arc; `set new`, `set add`, `set show` (with weak spots) |
| `pulsrack snapshots morph --slot-a 1 --slot-b 2 --percent 50 --json` | Morph continuously between two Kit Snapshots |

Run `pulsrack help` (or `pulsrack help <command>`) for all 20+ commands and options.
