# Elektrovault reference index

Elektrovault 0.9.0 (third party, HPPDMS, Electron). Written 2026-12-25 from the app's own code, **not from a walkthrough**: no screenshots, and nothing here was seen running. Layout details and dark/light appearance are unverified. Structure and behavior only; take no text, logo, icon or code.

Shell: left rail (navigation), main area, right inspector (selected pattern). Search field with ⌘K, saved state, Backups, panel toggle, "Back up now" in the header.

## S1 Sign-in gate
Shown when signed out. Sign in or create account. The library stays on the Mac. (Not wanted: our app has no accounts.)

## S2 Home
One card per machine (connection state, read, hide, remove), account box. With no machine: three setup steps (USB, USB MIDI mode, SysEx receive on).

## S3 Project: bank view
Banks as tabs, grid of 16 slots (8 or 16 wide). Status per pattern: Empty, Idea, WIP, Done, Live-ready; filter chips. Warnings: two entries in one slot; pattern changed on the machine since last read (nothing overwritten). Multi-select with ⌘/⇧-click and ⌘A, then batch copy/move. Drag a pattern onto a project (move, ⌥ copies) or a set. Octatrack adds parts and scene colours.

## S4 Project: list view
Sortable table of all patterns with the same status filters.

## S5 Inspector
Slot and kit, name, status switch, stats (BPM, key), tracks shown as the pad grid, "mixes well into" (tempo within 8 BPM and compatible key), notes, Move to, Copy to, Add to set, Find fits, Copy a track, favourite, delete.

## S6 Pattern detail
One pattern with previous/next, all tracks with preset, machine and instrument type (automatic or chosen).

## S7 Collections
Live-ready and Favourites across all projects. Global search results.

## S8 Set
Ordered steps with name, date, venue and notes; each step holds one pattern per machine. Add step, reorder by drag, delete.

## S9 Live rig
One column per machine, lead column marked. Pick patterns that fit: tempo and key check across machines, filter by status, step back and forward, name a combination, add to a set.

## S10 Perform
Per machine: playing now, next, set list. → next step, Space sends all, 1–n one machine, ← back. Sends Program Change. Warns when a project must be loaded first. MIDI monitor, rescan, audio scope and spectrum, phone remote on the local network.

## S11 On the machine
Read the machine (never writes). Projects with link state (catalogued, open, read patterns, link). Octatrack: read card or folder.

## S12 Sound pool
+Drive presets or loaded project's pool. Group by type, machine, tag, bank, own groups; filter text, type chips, starred, used in my patterns. Own nickname, tags, groups and notes; nothing renamed on the machine. Play on click (where the machine allows).

## S13 Dialogs and safety
Send pattern, copy or move, copy a track, new project/set, merge, link, MIDI settings, backups and recovery of an unreadable library, device history with undo, send feedback, updates.
Writes: back up the target, check it is unchanged, write, read back byte for byte, restore on mismatch. User still has to save the project on the machine.

## Navigation map
Home · Machines · Projects (per machine) · Collections (Live-ready, Favourites) · Sets and Live rig · Librarian (On the machine, Sound pool)

## Command map
Menu bar: standard only (About/Hide, File > Show Data Folder/Close, Edit undo to select all, View zoom/full screen, Window).
Keys: ⌘K search, ⌘[ back, ⌘A select bank, Esc close/clear, Perform: arrows, Space, 1–n.

## Data model guess
Machine · Project (name, device slot, device name, patterns) · Pattern (bank, slot, name, kit, BPM, key, status, favourite, notes, tracks) · Track (preset, machine, type) · Sound (bank, id, name, machine, tags, nickname, groups, favourite) · Set (name, date, venue, steps) · Step (pattern per machine, note, name)

## Limits seen in the code
Analog Rytm support is the MK1 protocol only; no Analog Four. Ours must do Rytm MKII and Four MKII.
