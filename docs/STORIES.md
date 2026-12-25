# Stories

Prioritized user stories for **Collider** (`~/Developer/Collider`), derived from `docs/BRIEF.md`, `docs/research/analog-rytm-collider.md`, and `docs/screens/INDEX.md`.

## M1: Core Kit & Flavor Loop

### S-001 Browse and switch Kits in the Library sidebar
As the user, I select a Kit in the sidebar or create a new one with `⌘N` so its 12 Tracks load immediately and persist across restarts.
Screens: kit
Acceptance:
- [snap] Sidebar lists Kits with voice summary badges and highlights the active Kit in Light and Dark modes.
- [self] Creating, renaming, or duplicating a Kit persists in the SwiftData store across app relaunch.
- [unit] A newly created Kit initializes all 12 Tracks with valid default machines (`BD Hard`, `SD Classic`, `RS Classic`, `CP Classic`, `BT Classic`, `XT Classic`, `CH Classic`, `OH Classic`, `CY Classic`, `CB Classic`), default parameter values, Master FX, 12 Scenes, and 12 Performances.
UX:
- Surface: Sidebar page (`NavigationSplitView` leading column).
- Flow: `⌘N` or toolbar `+` -> creates initialized Kit and selects it -> inline rename with Return, `⌘Z` undoes creation.
- Empty state: `ContentUnavailableView` with "No Kits Yet" and buttons "New Kit" and "Import Collider Archive…".
Status: done

### S-002 Select a Track from the persistent 12-Pad bar or F1–F12 keys
As the user, I click any of the 12 Rytm pads (`BD`..`CB`) in the bottom bar or press `1`–`=` / `F1`–`F12` to inspect and edit that Track's synthesis and modulation blocks, or click a pad's audition button to trigger a MIDI note.
Screens: kit, pattern, scenes, mixer
Depends: S-001
Acceptance:
- [snap] Persistent bottom 12-pad bar displays track number, track code (`T1 BD`..`T12 CB`), active machine short label, mute dot, lock badge, and highlights the selected Track.
- [self] Selecting Track 1..12 updates the Voice Editor cards and Right Inspector in the same frame.
- [unit] Choke groups (`RS`/`CP`, `BT`/`LT` where applicable, `CH`/`OH`, `CY`/`CB`) and per-track allowed machine lists enforce Analog Rytm OS 1.70 hardware constraints.
UX:
- Surface: Inline persistent bottom bar across all four workspaces.
- Flow: Click pad or press `1`–`=` -> active Track switches immediately without animation lag; `Shift+Click` toggles Track Mute.
Status: done

### S-003 Change a Track's synthesis Machine across all 34 OS 1.70 engines
As the user, I pick any allowed Analog Rytm OS 1.70 Machine (including `SY Raw`, `SY Chip`, `HH Lab`, `BD Acoustic`, `SD Acoustic`, and `SY Dual VCO`) for the selected Track and see its Synth page parameters update to match that engine.
Screens: kit
Depends: S-002
Acceptance:
- [snap] Synth card header shows the Machine menu and renders the exact 3–8 rotary encoders (`TUN`, `SWT`, `DEC`, etc.) for the active engine.
- [unit] Every Track (`1..12`) exposes only the exact OS 1.70 machines valid for that hardware voice circuit, and switching Machine preserves Sample, Filter, Amp, and LFO pages.
- [self] `⌘Z` restores the previous Machine and its parameter values.
UX:
- Surface: Inline menu in the Synth card header (`Changes one value on something already on screen`).
- Flow: Click Machine picker -> choose engine -> Synth encoders update -> `⌘Z` reverts.
Status: done

### S-004 Adjust Synth, Sample, Filter, Amp, and LFO rotary encoders simultaneously
As the user, I drag rotary encoders across `Trig`, `Synth`, `Sample`, `Filter`, `Amp`, and `LFO` cards on one screen (with `Shift+Drag` for fine precision and double-click to reset to default), or toggle "All Tracks" link mode to offset common parameters across all 12 unlocked Tracks.
Screens: kit
Depends: S-003
Acceptance:
- [snap] All six voice parameter cards render simultaneously in a clean 4-pt aligned grid with encoder arc, short code (`FRQ`, `RES`), formatted value, and zero scroll clutter at 1360×860.
- [unit] Double-clicking resets a parameter to `paramDefaultValue`, clamping respects `paramMin...paramMax` (including bipolar `-64...63` and `-128...127`), and "All Tracks" delta offsets skip locked Tracks and locked Parameters.
- [self] Parameter edits register coalesced undo actions on `UndoManager`.
UX:
- Surface: Inline cards on the `Kit` workspace (`⌘1`).
- Flow: Drag encoder vertically (`Shift` for 1-unit steps) -> value updates live and emits NRPN/CC -> double-click resets -> `⌘Z` undoes.
Status: done

### S-005 Lock Parameters, Pages, or Tracks against generative changes
As the user, I `Option+Click` any encoder, Page lock icon, or Track lock icon (or toggle Lock in the Inspector with `⌘L`) so cherished sounds like my kick drum stay untouched during Flavor generation, Randomization, and Morphing.
Screens: kit, inspector
Depends: S-004
Acceptance:
- [snap] Locked encoders, Pages, and Track pads display a crisp lock badge without obscuring numeric readouts.
- [unit] Locking a Track shields all its Pages and Parameters; locking a Page shields its Parameters; unlocking restores independent parameter locks.
UX:
- Surface: Inline toggle badge + Right Inspector (`⌘I`).
- Flow: `⌥Click` encoder or click Page/Track lock button -> lock badge toggles immediately -> subsequent Flavor/Randomize skips locked targets.
Status: done

### S-006 Generate musical Kits and Tracks with heuristic Flavors
As the user, I choose a *Flavor* (*Subs*, *Tonal*, *Snap*, *Dark*, *Dirty*, *Sparkle*) and press `⌘R` ("Roll Flavor") to generate musical, role-aware drum synthesis, filter, sample, and FX settings across unlocked Tracks while respecting the Master Filter Resonance safety limit.
Screens: kit
Depends: S-005
Acceptance:
- [snap] Toolbar and Flavor bar expose the active Flavor selector and "Roll Flavor" action.
- [unit] Each of the 6 Flavors shapes voice roles appropriately (e.g. *Subs* anchors low fundamental `BD`/`BT` tune & decay; *Snap* emphasizes fast attack/tick/transient envelopes; *Dark* tames LPF cutoff; *Dirty* drives `OVR`/bit-reduction/symmetrical distortion), never modifies locked items, and caps filter resonance when `limitFilterResonance` is enabled.
- [self] Rolling a Flavor pushes an undoable snapshot so `⌘Z` restores the exact prior Kit in one keystroke.
UX:
- Surface: Inline toolbar segmented/menu control on `Kit` workspace.
- Flow: Select Flavor -> click "Roll Flavor" (`⌘R`) -> unlocked voices update at once -> `⌘Z` reverts if unwanted.
Status: done

### S-007 Inspect and edit Retrig, Velocity Mod, and Aftertouch Mod in the Inspector
As the user, I open the Right Inspector (`⌘I`) to configure the Track's `Retrig` settings (`Rate`, `Length`, `Velocity Curve`, `Always On`), 4 `Velocity Mod` slots, 4 `Aftertouch Mod` slots, and voice flags (`Chromatic Mode`, `Envelope Reset`, `Velocity to Volume`).
Screens: kit, inspector
Depends: S-004
Acceptance:
- [snap] Inspector displays structured `Form` sections for Selected Parameter, Retrig, Velocity Modulation (4 destination + bipolar depth rows), Aftertouch Modulation, and Voice Flags.
- [unit] Modulation amounts (`-128...127`) and destination IDs serialize and round-trip cleanly.
UX:
- Surface: Inspector (`Shows details of the selection while people keep working`).
- Flow: Toggle Inspector (`⌘I` or toolbar button) -> adjust Retrig or Mod matrix -> changes apply inline with `⌘Z` support.
Status: done

## M2: Snapshots, Morphing & Archive Import

### S-008 Import legacy Collider.imazingapp and NSKeyedArchiver presets
As the user, I import `Collider.imazingapp` (or a folder of Collider `NSKeyedArchiver` files) so all my existing Kits, 12-slot Kit Snapshots, Tracks, MFX, Mixers, Scenes, and Performances load directly into Collider for Mac.
Screens: kit, snapshots
Depends: S-001
Acceptance:
- [unit] Importer parses real `bplist00` `NSKeyedArchiver` archives from `Collider.imazingapp` (`RYTMKit`, `RYTMTrack`, `RYTMSound`, `RYTMMFX`, `RYTMPage`, `RYTMParameter`, `RYTMRetrig`, `RYTMKitScenes`, `RYTMKitPerformances`, and 12-kit `Kit Snapshots`) with 100% parameter fidelity across all 18 Kits and 8 Snapshot banks in the user's archive.
- [self] Imported Kits and Snapshot Banks appear in the sidebar Library immediately without requiring a restart.
- [snap] Sidebar displays imported preset collections grouped clearly under Kits and Snapshot Banks.
UX:
- Surface: File > Import Collider Archive… (`⇧⌘I`) open panel or drag-and-drop onto window.
- Flow: Drop `.imazingapp` or choose file -> background parser decodes archives -> toast/status shows imported count ("Imported 18 Kits, 8 Snapshot Banks").
Status: done

### S-009 Store, recall, and morph across 12-Slot Kit Snapshots
As the user, I store Kits into 12 Snapshot slots (`S1`–`S12`), pick Snapshot A and Snapshot B, and drag the Morph fader (`0%`–`100%`) to continuously interpolate every unlocked parameter between them.
Screens: kit, snapshots
Depends: S-005, S-008
Acceptance:
- [snap] Snapshot Bank strip displays 12 numbered slots (occupied vs. empty), `A` and `B` endpoint badges, and a smooth Morph slider.
- [unit] Morphing at `0.0` equals Snapshot A, `1.0` equals Snapshot B, `0.5` rounds linear interpolation across continuous parameters while respecting parameter/track locks and discrete machine boundaries.
UX:
- Surface: Inline Snapshot strip in sidebar/header.
- Flow: `⌥Click` slot to capture current Kit -> assign `A` and `B` -> drag Morph fader -> click "Capture Morphed Kit" or `⌘Z` to revert.
Status: done

## M3: Pattern, Euclidean & Grooves

### S-010 Program 64-step Trigs, P-Locks, and Trig Conditions
As the user, I switch to the `Pattern` workspace (`⌘2`) to toggle steps across 4 pages of 16 steps (up to 64 steps per Track), set step Note, Velocity, Length, Microtiming, Retrig, and Trig Conditions (`1:2`, `2:4`, `FILL`, `!FILL`, `PRE`, `%` probability), and add per-step P-locks in the Inspector.
Screens: pattern
Depends: S-002
Acceptance:
- [snap] Pattern workspace shows a 16-step × 4-bar matrix (or compact 12-track overview + active track 16-step detail), track length/scale controls, BPM, and distinct visual markers for P-locked and conditional steps.
- [unit] Step toggling, variable track length (`1...64`), and P-lock assignment/removal preserve adjacent steps and serialize cleanly.
UX:
- Surface: Center workspace (`⌘2`) + Right Inspector for selected step's P-locks and `TRC`.
- Flow: Click step to toggle Trig -> `⌥Click` step to inspect/edit P-locks & `TRC` in Inspector.
Status: done

### S-011 Generate Euclidean rhythms, Genre Grooves, and Dilla Humanize
As the user, I enable the OS 1.70 Euclidean generator (`Pulses`, `Steps`, `Rotation`), apply curated drum groove templates (*Techno*, *Electro*, *Breakbeat*, *IDM*, *House*, *Boom Bap*), or click *Dilla Humanize* to inject subtle microtiming and velocity feel on unlocked sequences.
Screens: pattern
Depends: S-010
Acceptance:
- [snap] Euclidean controls (`Pulses`, `Steps`, `Offset` + visual step ring/preview) and Groove/Humanize bar render cleanly above the step grid.
- [unit] Bjorklund's Euclidean algorithm distributes `k` pulses evenly across `n` steps with rotation offset, *Dilla Humanize* applies bounded microtiming/velocity variance (`±` swing/drag on snares & hats), and Sequence Lock prevents overwriting locked tracks.
UX:
- Surface: Inline generator bar in `Pattern` workspace (`⌘2`).
- Flow: Drag Pulses/Steps or pick Groove -> pattern updates live -> `⌘Z` reverts.
Status: done

## M4: Scenes, Performances & Mixer/MFX/XY

### S-012 Edit, lock, and randomize 12 Scenes and 12 Performances with "Commit"
As the user, I switch to `Scenes & Perf` (`⌘3`) to assign up to 48 parameter locks across 12 Scene pads and 48 bipolar macro offsets across 12 Performance pads, lock my favorite pads, re-roll unlocked pads (`⌘R`), sweep live Performance sliders, and click **"Commit to Kit"** to bake active macro offsets permanently into the Kit.
Screens: scenes
Depends: S-005
Acceptance:
- [snap] Dual 4×3 pad grids for Scenes (`S1`–`S12`) and Performances (`P1`–`P12`) show per-pad lock icons, assignment counts, live macro depth faders (`0..127`), and the "Commit to Kit" action.
- [unit] Per-pad Lock protects locked Scene/Performance pads during macro randomization, and "Commit to Kit" adds scaled bipolar macro offsets to target parameters (clamped to `paramMin...paramMax`) and resets Performance depths to `0` with single-step Undo.
UX:
- Surface: Center workspace (`⌘3`) + Inspector for editing a pad's 4 target slots.
- Flow: Drag Performance faders to audition -> click "Commit to Kit" -> base Kit adopts exact sound and faders zero out (`⌘Z` restores).
Status: done

### S-013 Mix 12 Channels, sculpt Master FX, and perform on Dual 2D XY Pads
As the user, I switch to `Mixer & FX` (`⌘4`) to balance 12 channel strips (`Level`, `Pan`, `Delay Send`, `Reverb Send`, `Mute`, `Solo`), dial in `Delay`, `Reverb`, `Distortion`, `Compressor`, and `FX LFO`, and drag two assignable 2D XY pads (e.g. *Filter Sweep / Resonance* and *Delay Throw / Overdrive*) with optional spring-back on release.
Screens: mixer
Depends: S-004
Acceptance:
- [snap] 12 aligned vertical channel faders sit beside the Master FX cards and two interactive 2D XY vector pads in Light and Dark modes.
- [unit] Solo logic mutes non-soloed channels non-destructively, Mixer presets save/recall the 48 channel parameters, and spring-back returns XY coordinates to anchor values on release when enabled.
UX:
- Surface: Center workspace (`⌘4`).
- Flow: Drag fader or 2D XY puck -> parameters update smoothly and transmit NRPN/CC.
Status: done

## M5: CoreMIDI, SysEx & Chromatic/Pad Layering

### S-014 Configure CoreMIDI ports, channels, NRPN streaming, and 0x80 SysEx sync
As the user, I select my Analog Rytm MIDI In/Out ports (USB-MIDI or DIN alongside Overbridge) in Settings or the toolbar popover, stream live 14-bit NRPN / 7-bit CC tweaks, import/export `.syx` files, and stage `Pull from Rytm` / `Push to Rytm` (`0x80` live workbuffer) with diff protection before overwriting hardware.
Screens: settings, kit
Depends: S-001
Acceptance:
- [snap] Settings > MIDI & Hardware tab shows MK1/MK2 model selector, CoreMIDI In/Out pickers, channel mapping (Tracks 1–12, FX 13, Auto 14, Perf 15), NRPN throttle rate, and Overbridge coexistence hint.
- [unit] NRPN encoder generates exact 4-CC frames (`CC 99`, `CC 98`, `CC 6`, `CC 38`) per Elektron Analog Rytm MK1/MK2 MIDI table, and 7-bit Elektron SysEx packer/unpacker (`F0 00 20 3C 07 00 ... F7`) encodes/decodes valid 7-bit packed frames with 14-bit checksum verification.
UX:
- Surface: Settings (`⌘,`) + toolbar MIDI status pill popover.
- Flow: Pick Rytm MIDI endpoints -> live knob edits stream immediately; click "Push to Rytm" -> async SysEx queue transmits with progress badge.
Status: done

### S-015 Play Chromatic pitches and link multi-track Drumpad layers
As the user, I toggle Chromatic mode or link two or more Pads (e.g. `BD` + `BT` or `SD` + `CP`) in the bottom bar so hitting one pad triggers layered drum voices simultaneously or plays the active Track across chromatic semitones (`-24...+24`).
Screens: kit
Depends: S-002, S-014
Acceptance:
- [snap] Bottom bar mode toggle switches cleanly between `12 Pads`, `Pad Link`, and `Chromatic` octave strip.
- [unit] Triggering a linked pad dispatches MIDI notes for every linked Track channel simultaneously; Chromatic keys emit note offsets `12...60` on the Track's MIDI channel.
UX:
- Surface: Persistent bottom pad strip.
- Flow: Toggle `Chromatic` or `Link` pill -> click pads or press `Z`–`M` keys to audition.
Status: done

## M6: Polish, App Icon & Verification

### S-016 Craft Liquid Glass macOS App Icon and verify Light/Dark snapshots
As the user, I recognize Collider immediately in the macOS Dock via a custom Liquid Glass icon (`Icon/AppIcon.icon`), customize accent colors in Settings > Appearance, and run automated self-tests and Light/Dark layout verification across every page.
Screens: kit, pattern, scenes, mixer, settings
Depends: S-001, S-010, S-012, S-013, S-014
Acceptance:
- [self] `tools/make_icon.sh`, `tools/grid-lint.sh`, `tools/selftest.sh`, and `swift test` all exit `0`.
- [snap] Every workspace (`kit`, `pattern`, `scenes`, `mixer`) and Settings tab renders cleanly in both Light and Dark mode with zero clipping, off-grid edges, or inactive window focus bugs.
Status: done

## M7: Safe writes (from the Elektrovault reference and PatchwERK)

### S-017 Back up the target before every write
As the user, when I send a Kit or Pattern to the Rytm, Pulsrack first saves what is in the target so I can get it back.
Screens: elektrovault/INDEX.md S13
Acceptance:
- [unit] A send without a successful backup read does not write.
- [manual] On the Rytm MKII the saved bytes restore the previous state.
UX:
- Surface: the existing send action; no new window.
- Words: "Vorher gesichert"; on failure "Nicht gesendet: Sichern fehlgeschlagen".
Status: todo

### S-018 Verify a write by reading it back
As the user, I see whether the device really holds what I sent.
Screens: elektrovault/INDEX.md S13
Depends: S-017
Acceptance:
- [unit] A differing read-back writes the saved bytes back and reports it.
- [unit] A target that changed since I last saw it is not overwritten without asking.
- [manual] Verified once on hardware for Kit and Pattern.
UX:
- Surface: status line at the send action; an alert only on mismatch.
Status: todo

### S-019 Undo the last send from a device history
As the user, I open the list of sends and put the previous content back.
Screens: elektrovault/INDEX.md S13
Depends: S-017
Acceptance:
- [self] Each send adds an entry with time, target and backup.
- [snap] History page lists device sends apart from library versions.
UX:
- Surface: a section on the existing History page.
- Words: "Zurückholen".
Status: todo

## M8: Projects and patterns at a glance

### S-020 See all patterns of a project by bank
As the user, I browse banks A to H with 16 slots each and see what is in every slot.
Screens: elektrovault/INDEX.md S3 S4
Depends: S-017
Acceptance:
- [snap] Grid and sortable list, light and dark.
- [unit] Reading a project never writes to the device.
UX:
- Surface: page in the Library, grid or list switch.
- Empty state: "Noch kein Projekt gelesen" with a read button.
Status: todo

### S-021 Mark a pattern's state
As the user, I mark a pattern as Idee, In Arbeit, Fertig or Live-bereit and filter by it.
Screens: elektrovault/INDEX.md S3 S7
Depends: S-020
Acceptance:
- [unit] State survives a new read of the device and a restart.
- [snap] Filter chips and a Live-bereit collection.
UX:
- Surface: inline control in the inspector and context menu.
Status: todo

### S-022 Notice patterns changed on the device
As the user, after reading again I see which patterns changed, and nothing of mine is overwritten.
Screens: elektrovault/INDEX.md S3
Depends: S-020
Acceptance:
- [unit] A changed pattern is marked and keeps my name, state and notes.
UX:
- Surface: a mark on the slot and one banner with "Markierungen löschen".
Status: todo

### S-023 Give a pattern a name, key and notes
As the user, I write down what a pattern is and what to turn when I play it.
Screens: elektrovault/INDEX.md S5 S6
Depends: S-020
Acceptance:
- [self] Name, key and notes persist and are searchable.
UX:
- Surface: existing inspector.
Status: todo

## M9: Stage

### S-024 Put one Rytm and one Four pattern into a set step
As the user, a setlist step holds both instruments, with a note.
Screens: elektrovault/INDEX.md S8
Depends: S-020
Acceptance:
- [unit] Existing setlists load unchanged.
- [snap] Step shows both instruments.
Status: todo

### S-025 Find patterns that fit
As the user, I see which patterns on the other instrument fit in tempo and key.
Screens: elektrovault/INDEX.md S5 S9
Depends: S-023 S-024
Acceptance:
- [unit] Fit: at most 8 BPM apart and a compatible key.
Status: todo

### S-026 Perform the set from the keyboard
As the user, I step through the set, see now and next, and send with Space.
Screens: elektrovault/INDEX.md S10
Depends: S-024
Acceptance:
- [snap] Perform view shows now, next and the list.
- [unit] Nothing is sent without a cued step.
- [manual] Both instruments change pattern together.
Status: todo

### S-027 Control the set from my phone
As the user, I move to the next step from my phone on the same network.
Screens: elektrovault/INDEX.md S10
Depends: S-026
Acceptance:
- [unit] Requests without the pairing code are refused.
- [manual] Works over a phone hotspot.
Status: todo

## M10: Sound pool

### S-028 Group sounds my way
As the user, I add nicknames, tags and groups to sounds and see which patterns use them.
Screens: elektrovault/INDEX.md S12
Depends: S-020
Acceptance:
- [unit] Nothing is renamed on the device.
- [snap] Grouping by type, machine, tag and group.
Status: todo

## Dropped

- **Multitrack USB audio streaming & AU/VST plugin hosting**: Handled natively by Elektron Overbridge; Collider focuses on generative sound design, patterns, macros, and MIDI/SysEx control.
- **Raw `.wav` sample waveform upload & audio slicing to `+Drive`**: Handled by Elektron Transfer.
- **User accounts, cloud login, analytics, and telemetry**: Personal macOS studio instrument; 100% local data and offline-capable.
- **Elektrovault sign-in, account and cloud sync**: local app, no accounts (S1, S2 account box).
- **Elektrovault Digitone, Digitakt and Octatrack support**: the studio here is Rytm MKII and Four MKII (assumption, S2 S11).
- **In-app updates and feedback form**: only for the vendor.
