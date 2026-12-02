# Collider

A native macOS generative sound-design, pattern, macro, and snapshot studio for the Elektron Analog Rytm MK1 & MK2 (OS 1.70+).

## Replaces
Collider for iPad (`com.marcoskohler.Collider`), iPad-to-Mac USB MIDI dongle juggling, and destructive hardware menu-diving on the Analog Rytm.

## Main jobs
1. **Generate, edit & morph Kits (`⌘1`)**: View and sculpt all 12 drum voices across all 34 OS 1.70 synthesis machines (`SYN`, `SMP`, `FLTR`, `AMP`, `LFO`, `RETRIG`, `VEL/AT MOD`) simultaneously, roll musical *Kit Flavors* (*Subs, Tonal, Snap, Dark, Dirty, Sparkle*) with parameter/page/track Locks and `⌘Z` undo, and morph across 12-slot **Kit Snapshots**.
2. **Mutate 64-step Patterns & Euclidean grooves (`⌘2`)**: Build and humanize rhythms per track with OS 1.70 Euclidean generators, *Curated MK3/MK5* & genre grooves, *Dilla Humanize*, automated Trig Conditions (`TRC`, `FILL`), microtiming, and step P-lock lanes.
3. **Build Scenes, Performances, Mix & XY throws (`⌘3` / `⌘4`)**: Randomize or hand-craft 12 Scene pads and 12 Performance macros with **per-pad Lock guardrails** and live **"Commit to Kit"**, mix 12 channels + Master FX (`Delay`, `Reverb`, `Distortion`, `Compressor`, `FX LFO`) with dual 2D XY pads, and sync non-destructively over CoreMIDI (14-bit NRPN/CC + `0x80` workbuffer SysEx, USB-MIDI or DIN alongside Overbridge).
4. **Import & curate presets (`⌘0`)**: Directly import legacy `Collider.imazingapp` (`NSKeyedArchiver`) Kits, 12-slot Kit Snapshots, Tracks, MFX, Mixers, Scenes, and Performances alongside `.syx` files.

## Data
- **`Kit`**: `name`, `isLocked`, 12 `Track`s (machine `0..33`, `Trig`/`Synth`/`Sample`/`Filter`/`Amp`/`LFO` pages, `Retrig`, 4× `VelMod`, 4× `AftertouchMod`, parameter/page/track locks), `MasterFX` (track 13: Delay, Reverb, Dist, Comp, FX LFO, resonance safety cap), 12 `Scene`s (48 lock entries + per-pad lock), 12 `Performance`s (48 bipolar macro entries + per-pad lock).
- **`SnapshotBank`**: 12-slot `Kit` or `Pattern` array with continuous A/B morph cursor and staging diff against live hardware buffer.
- **`Pattern`**: 12 `TrackSequence`s (up to 64 `StepTrig`s with note, velocity, length, microtiming, retrig, `TRC` condition, P-locks, Euclidean pulse/step/offset, scale/length, sequence lock) + `bpm`.
- **`MIDIProfile`**: MK1/MK2 model, OS 1.70 mode, input/output CoreMIDI endpoints (USB-MIDI or DIN + Overbridge), channel map (Tracks 1–12, FX, Auto, Perf), NRPN rate limit & SysEx pacing.

## Shape
Resizable 3-pane landscape window (`NavigationSplitView`: Left Snapshot/Library/Flavor sidebar `⌘0`, Center workspace `⌘1–⌘4` above a persistent 12-Pad / Chromatic / Transport / SysEx bar, Right contextual Lock & P-Lock Inspector `⌘I`), macOS 26 or later.
Local data (SwiftData + `.syx` & legacy `Collider` `NSKeyedArchiver` import/export). Works 100% offline or live-connected. No accounts.

## System hooks
CoreMIDI (`MIDISendSysex` async workbuffer queue + 14-bit NRPN/CC input/output), Finder drag-and-drop for `.syx` and `.imazingapp` / Collider preset files, `UndoManager` (`⌘Z`), and a local CLI (`collider-cli`) for automated verification and SysEx probing.

## Reference
Collider - For The Analog Rytm (Marcos Kohler) for generative workflows and archive compatibility; Elektron Overbridge for simultaneous desktop voice layout and tactile pro-audio controls.

## Look
Native macOS pro-audio instrument ("like Elektron Overbridge meets native macOS"): custom precision rotary encoders with lock badges and modulation arcs, illuminated velocity/scene/step pads, Elektron warm amber-orange (`#FF6A00`) accent paired with semantic page colors, and full Light and Dark appearance support.

## Not in version one
- Multitrack USB audio streaming or AU/VST plugin hosting (Elektron Overbridge handles audio stems).
- Raw `.wav` sample waveform upload or audio slicing to `+Drive` (Elektron Transfer handles sample files).
- Cloud accounts, telemetry, or multi-user sharing (later: optional iCloud Drive folder sync).
