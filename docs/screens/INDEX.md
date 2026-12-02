# Collider Reference Index & Archive Schema

Reverse-engineered from [Collider.imazingapp](file:///Users/a/Documents/elektron%20collider/Collider.imazingapp) (`com.marcoskohler.Collider`, item ID `1024379666`) and verified against public Collider documentation.

## 1. Screen & Mode Map (iPad Reference → Native macOS Workspace)

| # | Collider Mode | What It Shows & Controls | macOS Translation |
| --- | --- | --- | --- |
| 01 | **Kit & Voice Editor** (`⌘1`) | 12 drum tracks (`BD`, `SD`, `RS`, `CP`, `BT`, `LT`, `MT`, `HT`, `CH`, `OH`, `CY`, `CB`), per-track pages (`TRIG`, `SYN`, `SMP`, `FLTR`, `AMP`, `LFO`, `RETRIG`, `VEL/AT MOD`), Track Machine picker (34 OS 1.70 machines), "All Tracks" simultaneous offset mode, *Kit Flavors* (*Subs, Tonal, Snap, Dark, Dirty, Sparkle*), parameter/page/track Locks. | Center multi-card voice grid showing Synth, Sample, Filter, Amp, and LFO simultaneously (Overbridge-style, zero paging) above persistent 12-pad bar; Right Inspector for Retrig, 4× Vel Mod, 4× AT Mod, Chromatic/EnvReset flags, and exact numeric/NRPN values. |
| 02 | **Pattern, Step & Euclidean** (`⌘2`) | 64-step trig grid per track, Euclidean generator (pulses/steps/offset), *Curated MK3/MK5* & 300+ genre drum grooves, *Dilla Humanize*, Note/Velocity/Length/Microtiming/Retrig lanes, automated Trig Conditions (`TRC`, `FILL`, `!FILL`), P-Lock distribution, variable track length & scale. | Center 64-step multi-lane sequencer + Euclidean ring/bar header; Left Sidebar groove & algorithm picker; Right Inspector for per-step P-locks, microtiming, and TRC. |
| 03 | **Scenes & Performances** (`⌘3`) | 12 Scene pads (instant multi-parameter locks, `selectedScene`, up to 48 lock entries) and 12 Performance pads/faders (continuous bipolar macro sweeps, up to 48 entries), targeted macro randomization (with optional MFX inclusion), and **"Commit"** slider to bake live Performance offsets into base Kit values. | Dual 4×3 pad matrix + macro depth faders, upgraded with **per-pad Lock toggles** ("re-roll unlocked pads only") and live "Commit to Kit" preview diff. |
| 04 | **Mixer, Master FX & XY** (`⌘4`) | 12-channel fader strip (`LEVEL`, `PAN`, `DEL`, `REV`, `MUTE`, `SOLO`), Master FX pages (`Delay`, `Reverb`, `Distortion`, `Compressor`, `FX LFO`, `MFX Level`), and live 2D XY pads (Master Filter, FX Throws, Overdrive/Distortion). | 12-channel studio console + Master FX rack + dual assignable 2D XY vector pads with spring-back / latch modes. |
| 05 | **Snapshots, Library & Pads** (Sidebar `⌘0` + Bottom Bar) | 12-slot **Kit Snapshots** bank, continuous A/B Snapshot & Track Morphing fader, saved presets (`Kits`, `Kit Snapshots`, `Tracks`, `MFX`, `Mixers`, `Scenes`, `Performances`, `Patterns`), 12 velocity Drumpads with multi-track pad-link layering, Chromatic keyboard mode, and CoreMIDI/SysEx `Receive` / `Send` controls. | Persistent Left Library & 12-Slot Snapshot Morph Bank + Persistent Bottom 12-Pad / Chromatic / Transport / SysEx Queue Strip. |

---

## 2. Reverse-Engineered `NSKeyedArchiver` Data Schema

All saved preset files in `Container/Documents/` inside `Collider.imazingapp` are unencrypted `bplist00` (`NSKeyedArchiver`) archives:

### Container Directories & Observed User Presets
- `Kits/` (18 files, ~127 KB each): `Default Kit`, `MK1`, `MK2`, `Real 808 Kit`, `DVCO + 808`, `Impulse Kit`, `Impulse Bass Kit`, `Noise Kit`, `Samples Kit`, `Solvable (4-13-24)`, `Arum (4-13-24)`, `Boldness (3-3-24)`, `Sejoin (2-21-24)`, `Stroky (2-21-24)`, `Frenum (12-27-23)`, `Tesuque (12-27-23)`, `Adynamic (6-23-23)`, `Badawi (6-23-23)`
- `Kit Snapshots/` (8 files, ~2.09 MB each): `NSMutableArray` of **12 `RYTMKit` objects** (`Recent Kit Snapshots`, `Solvable`, `Arum`, `Boldness`, `Sejoin`, `Stroky`, `Frenum`, `Tesuque`)
- `Tracks/` (4 files, ~9.5–10.1 KB each): Single `RYTMTrack` (`BT 808`, `SDNA 808`, `SDCL 808`, `Impulse Bass`)
- `Performances/` (6 files, ~2.9 KB each): `RYTMKitPerformances` (`Collapsed Mixer`, `Random MFX`, `Crapulate`, `Pompa Cynoid`, `Jeel Homocoela`, `Nucleoid Toddle`)
- `Scenes/` (2 files, ~2.9 KB each): `RYTMKitScenes` (`Collapsed Mixer`, `Random MFX`)
- `MFX/` (2 files, ~6.1 KB each): `RYTMMFX` (`Wet Chorus`, `Asymm MFX`)
- `Mixers/` (1 file, ~5.7 KB): `NSMutableArray` of **48 `RYTMParameter` objects** (4 per track × 12 tracks: `LEVEL`, `PAN`, `DEL`, `REV`)
- `Patterns/`, `Pattern Snapshots/`, `Pages/`, `Projects/`: Empty folders ready for sequencer & project documents
- `Preferences/com.marcoskohler.Collider.plist`: `Limit Master Filter Resonance` (`True`—safety cap to protect ears/speakers during randomization), `Load Included Saves` (`True`)

### Archived Class Hierarchy
- **`RYTMKit`**: `name: String`, `lock: Bool`, `tracks: [RYTMTrack]` (12), `mfx: RYTMMFX`, `scenes: RYTMKitScenes`, `performances: RYTMKitPerformances`
- **`RYTMTrack`**: `name: String`, `trackNumber: Int` (`1..12`), `lock: Bool`, `sound: RYTMSound`, `trackPage: RYTMPage` (`type=11`), `retrig: RYTMRetrig`, `aftertouch: RYTMParameter`, `atMods: [RYTMAfterTouchMod]` (4 slots), `velMods: [RYTMVelocityMod]` (4 slots)
- **`RYTMSound`**: `soundName: String`, `soundTrackNumber: Int`, `lock: Bool`, `soundTrigPage` (`type=0`), `soundSynthPage` (`type=1`), `soundSamplePage` (`type=2`), `soundFilterPage` (`type=3`), `soundAmpPage` (`type=4`), `soundLFOPage` (`type=5`), `soundChromaticMode` (`SCM: 0..3`), `envReset` (`SER: 0..2`), `velToVol` (`VTV: 0..1`), `legacyFXSend` (`LFX: 0..1`)
- **`RYTMMFX`** (`trackNumber=13`): `name: String`, `lock: Bool`, `level: RYTMParameter` (`0..127`, def `110`), `delayPage` (`type=6`), `reverbPage` (`type=7`), `distPage` (`type=8`), `compPage` (`type=9`), `lfoPage` (`type=10`)
- **`RYTMPage`**: `type: Int` (`0..11`), `trackNumber: Int`, `lock: Bool`, `parameters: [RYTMParameter]`
- **`RYTMParameter`**: `paramName: String`, `paramShortName: String`, `paramCurrentValue: Int`, `paramDefaultValue: Int`, `paramMin: Int`, `paramMax: Int`, `allowedValues: [Int]`, `paramLock: Bool`, `paramTrackNumber: Int`, `dirty: Bool`
- **`RYTMRetrig`**: `trackNumber: Int`, `lock: Bool`, `retrig` (`0..16`, def `9`), `length` (`0..127`, def `46`), `velCurve` (`-128..127`, def `0`), `alwaysOn` (`0..1`, def `0`)
- **`RYTMAfterTouchMod` / `RYTMVelocityMod`**: `trackNumber: Int`, `type: Int` (destination ID), `amount: Int`, `lock: Bool`
- **`RYTMKitScenes`**: `selectedScene: Int` (`0..11`, `255` = none), `lock: Bool`, `entries: [RYTMSceneEntry]` (48 entries: `pad: 0..11`, `trackNumber`, `type`, `value`, `lock`)
- **`RYTMKitPerformances`**: `lock: Bool`, `entries: [RYTMPerformanceEntry]` (48 entries: `pad: 0..11`, `trackNumber`, `type`, `value`, `lock`)

### Page & Parameter Map (`RYTMPage.type`)
- **`0` Trig**: `NOT (-24..24)`, `VEL (0..127, def 100)`, `LEN (0..127, def 14)`, `SYN (0..1)`, `SMP (0..1)`, `ENV (0..1)`, `LFO (0..1)`
- **`1` Synth**: 3 to 8 machine-specific parameters (e.g. `BDHD`, `BDSI`, `BTCL`, `SDCL`, `SDHD`, `SDNA`, `RSCL`, `RSHD`, `CPCL`, `XTCL`, `CHCL`, `CHMT`, `OHCL`, `OHMT`, `CYCL`, `CBCL`, `NOIS`, `PULS`, `DVCO`, plus OS 1.70 `BD Acoustic`, `SD Acoustic`, `HH Lab`, `SY Chip`, `SY Raw`)
- **`2` Sample**: `TUN (-24..24)`, `FIN (-64..63)`, `BR (0..127)`, `SMP (0..127)`, `STA (0..120)`, `END (0..120, def 120)`, `LOP (0..1)`, `LEV (0..127, def 100)`
- **`3` Filter**: `ATK (0..127)`, `DEC (0..127, def 64)`, `SUS (0..127)`, `REL (0..127, def 64)`, `FRQ (0..127, def 127)`, `RES (0..127)`, `TYP (0..6)`, `ENV (-64..63)`
- **`4` Amp**: `ATK (0..127)`, `HLD (0..127)`, `DEC (0..127, def 127)`, `OVR (0..127)`, `DEL (0..127)`, `REV (0..127)`, `PAN (0..127, def 64)`, `VOL (0..127, def 110)`
- **`5` LFO**: `SPD (-64..63, def 48)`, `MUL (0..23, def 4)`, `FAD (-64..63)`, `DST (0..28)`, `WAV (0..6)`, `SPH (0..127)`, `MOD (0..4)`, `DEP (-128..127)`
- **`6` Delay**: `TIM (1..128, def 24)`, `X (0..1)`, `WID (0..127, def 64)`, `FDB (0..127, def 32)`, `HPF (0..127, def 32)`, `LPF (0..127, def 96)`, `REV (0..127)`, `VOL (0..127, def 110)`
- **`7` Reverb**: `PRE (0..127, def 8)`, `DEC (0..127, def 40)`, `FRQ (0..127, def 64)`, `GAI (0..127, def 32)`, `HPF (0..127, def 32)`, `LPF (0..127, def 96)`, `VOL (0..127, def 110)`
- **`8` Distortion**: `AMT (0..127)`, `SYM (-64..63)`, `DOV (0..127)`, `DEL (0..1)`, `REV (0..1, def 1)`
- **`9` Compressor**: `THR (0..127, def 96)`, `ATK (0..6, def 2)`, `REL (0..7, def 2)`, `MUP (0..127)`, `RAT (0..3)`, `SEQ (0..3, def 1)`, `MIX (0..127)`, `VOL (0..127, def 64)`
- **`10` FX LFO**: `SPD (-64..63, def 48)`, `MUL (0..23, def 4)`, `FAD (-64..63)`, `DST (0..26)`, `WAV (0..6)`, `SPH (0..127)`, `MOD (0..4)`, `DEP (-128..127)`
- **`11` Track**: `LEVEL (0..127, def 110)`, `MUT (0..1)`, `SOL (0..1)`, `MAC (0..33)` (expanded from `0..28` to `0..33` for OS 1.70)
