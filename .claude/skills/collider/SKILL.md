---
name: collider
description: Drive the Collider Analog Rytm MK1/MK2 (OS 1.70) macOS studio app from the shell (`collider`) or via MCP (`collider mcp`): inspect and sculpt Kits across all 34 OS 1.70 machines, roll Flavors, morph 12-slot Snapshots, program 64-step Euclidean & Dilla patterns, manage Scenes/Performances, import .imazingapp/.syx files, and stream CoreMIDI NRPN/SysEx.
---

# Collider CLI & MCP Server

`collider` controls the live `Collider.app` window over a private Unix socket (`~/Library/Application Support/Collider/agent.sock`). Every change updates the Rytm MKII faceplate UI and CoreMIDI output immediately.

## MCP Server Registration

```bash
# Claude Code
claude mcp add --scope user collider -- ~/Applications/Collider.app/Contents/MacOS/Collider mcp

# OpenAI Codex
codex mcp add collider -- ~/Applications/Collider.app/Contents/MacOS/Collider mcp
```

Or in `claude_desktop_config.json` / `mcp_config.json`:
```json
{
  "mcpServers": {
    "collider": {
      "command": "/Users/a/Applications/Collider.app/Contents/MacOS/Collider",
      "args": ["mcp"]
    }
  }
}
```

## Rules

- Always pass `--json` in shell scripts and read the single JSON object on stdout.
- Destructive commands (`kits delete`, `midi sync --push`, `midi sync --export-syx`) preview changes first; add `--yes` after user confirmation.
- Isolate experiments from real studio data by prefixing `APP_STORE=/tmp/collider-test.store`.

## Main Commands

| Command | Does |
| --- | --- |
| `collider status --json` | Live Kit, selected Track, Machine, BPM, Deck, Pad Mode, MIDI state |
| `collider tracks update --track 1 --machine "SY Raw" --json` | Switch any Track across valid OS 1.70 synthesis engines |
| `collider params set --track 1 --page filter --param FRQ --value 84 --json` | Adjust any Synth/Sample/Filter/Amp/LFO/FX parameter live |
| `collider flavor roll --flavor Subs --json` | Roll a heuristic Flavor across unlocked voices |
| `collider pattern generate --track 9 --pulses 5 --steps 16 --humanize true --json` | Generate Euclidean trigs & Dilla Humanize feel |
| `collider snapshots morph --slot-a 1 --slot-b 2 --percent 50 --json` | Morph continuously between two Kit Snapshots |

Run `collider help` (or `collider help <command>`) for all 20+ commands and options.
