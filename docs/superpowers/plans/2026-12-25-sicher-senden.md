# Sicher senden Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every send to the Rytm is read back, taken back if it went wrong, and can be undone from the History page.

**Architecture:** `send` in `RytmTransferModel.swift` and `sendSelectedSoundToRytm` already read and back up the target first and write only working memory. A small rule type in PulsrackKit adds send → read back → restore. A JSON log beside the backup files feeds the History page.

**Tech Stack:** Swift 6, SwiftUI, Swift Testing, CoreMIDI through `RytmMIDIService`.

**Spec:** `docs/STORIES.md` S-017, S-018, S-019.

## Global Constraints

- Everything sent to a device goes through `RytmMIDIService`, which enforces "Nur Lesen".
- Only working memory is written, never a stored slot.
- UI text is German. Words: "Vorher gesichert", "Nicht gesendet: Sichern fehlgeschlagen", "Zurückholen".
- Never test against the real database in `~/Library/Application Support/Pulsrack/`.
- Build without warnings; grid checks PASS; look at light and dark snapshots.
- Call something tested on hardware only after the hardware answered.

## Review Focus

- The Rytm changes some bytes itself when storing: a good send would be reported as wrong and taken back. Task 4 checks this on hardware before the feature counts as done.
- Cable pulled between send and read-back: report "nicht geprüft", send nothing more (Task 1).
- A second send (button or agent) while one runs: refused by `canTransfer`; `isSysExBusy` stays set through read-back and restore (Task 2).
- Backup file of a history entry deleted by hand: "Zurückholen" is disabled, nothing is sent (Task 3).
- Damaged or missing log file: History shows an empty list and sending still works (Task 3).

## Already done (S-017)

Kit, Pattern and Sound sends read the target, write a `.syx` backup and send nothing if either step fails. The only change is the success wording (Task 2).

---

### Task 1: The write rule

**Files:**
- Create: `Sources/PulsrackKit/VerifiedWrite.swift`
- Test: `Tests/PulsrackKitTests/VerifiedWriteTests.swift`

**Interfaces:**
- Consumes: `ElektronSysEx.Dump`
- Produces: `public enum VerifiedWrite` with `enum Outcome: String, Codable, Sendable { case verified, sendFailed, unverified, restored, restoreFailed }` and
  `static func run(previous: ElektronSysEx.Dump, next: ElektronSysEx.Dump, isolation: isolated (any Actor)? = #isolation, send: (ElektronSysEx.Dump) async -> Bool, read: () async -> ElektronSysEx.Dump?) async -> Outcome`

- [ ] **Step 1: Write the failing tests** with a stand-in device (a local `raw` array and a list of sent dumps). `previous.raw = [1]`, `next.raw = [2]`:
  - `matchingReadBackIsVerified`: `.verified`, sent == `[next]`
  - `failedSendReadsNothing`: send returns false → `.sendFailed`, read count 0
  - `silentDeviceIsUnverified`: read returns nil → `.unverified`, sent == `[next]`
  - `wrongReadBackRestores`: first read `[9]`, second `[1]` → `.restored`, sent == `[next, previous]`
  - `failedRestoreIsReported`: both reads `[9]` → `.restoreFailed`
- [ ] **Step 2:** Run `swift test --scratch-path ~/Library/Developer/Pulsrack/test-build --filter VerifiedWriteTests`. Expected: FAIL, `VerifiedWrite` not found.
- [ ] **Step 3: Implement** `run`; compare only `raw`.
- [ ] **Step 4:** Same command. Expected: 5 tests PASS.
- [ ] **Step 5: Commit** `Sends can be checked by reading them back`

### Task 2: Use it for Kit, Pattern and Sound, and ask before overwriting changes

**Files:**
- Modify: `Sources/Pulsrack/RytmTransferModel.swift`, `Sources/Pulsrack/SoundPoolModel.swift`, `Sources/Pulsrack/Models.swift`, `Sources/Pulsrack/ContentView.swift`
- Modify: `Sources/PulsrackKit/VerifiedWrite.swift`, test file of Task 1

**Interfaces:**
- Consumes: `VerifiedWrite.run`
- Produces: `static func changedSinceSeen(_ current: ElektronSysEx.Dump, seen: [UInt8]?) -> Bool`; `AppModel.verifiedSend(previous:next:) async -> VerifiedWrite.Outcome` (sends with `midiProfile.sysexPacingMs`, waits 500 ms, reads with `fetchWorking(object, number:)`); `AppModel.overwriteQuestion: ElektronSysEx.Object?`

- [ ] **Step 1: Write the failing test** `changedOnlyWhenSeenAndDifferent`: `seen: nil` → false; equal → false; different → true.
- [ ] **Step 2:** Run the filtered tests. Expected: FAIL.
- [ ] **Step 3: Implement** `changedSinceSeen`, then `verifiedSend` and replace the two direct `sendSysEx` calls with it.
- [ ] **Step 4: Remember what was seen.** Keep `seenRaw: [ElektronSysEx.Object: [UInt8]]` for Kit and Pattern, set on every received and every verified dump. If `changedSinceSeen`, send nothing, set `overwriteQuestion`, and show a confirmation: title "Am Rytm wurde etwas geändert", buttons "Trotzdem senden" (destructive) and "Abbrechen". "Trotzdem senden" runs the send again, which reads and backs up again.
- [ ] **Step 5: Status texts** per outcome:
  - verified: "Gesendet und geprüft. Vorher gesichert."
  - sendFailed: "<Objekt> konnte nicht gesendet werden."
  - unverified: "Gesendet, aber nicht geprüft: keine Antwort vom Rytm. Vorher gesichert."
  - restored: alert "Der Rytm hatte etwas anderes. Der vorherige Stand wurde zurückgeschrieben."
  - restoreFailed: alert "Zurückschreiben nicht bestätigt. Die Sicherung liegt in „Backups“."
  - backup error: "Nicht gesendet: Sichern fehlgeschlagen (<Fehler>)."
- [ ] **Step 6:** `./build.sh` (no warnings), unit tests, `tools/selftest.sh` (exit 0).
- [ ] **Step 7: Commit** `Sends are verified, and changes on the Rytm are not overwritten without asking`

### Task 3: Send history with "Zurückholen"

**Files:**
- Create: `Sources/PulsrackKit/SendLog.swift`, `Tests/PulsrackKitTests/SendLogTests.swift`
- Modify: `Sources/Pulsrack/RytmTransferModel.swift`, `Sources/Pulsrack/SoundPoolModel.swift`, `Sources/Pulsrack/HistoryWorkspaceView.swift`, `Sources/Pulsrack/SeedData.swift`, `Sources/Pulsrack/SelfTest.swift`

**Interfaces:**
- Consumes: `backUp(_:) throws -> URL`, `verifiedSend`
- Produces: `public struct SendRecord: Codable, Identifiable, Sendable { id: UUID; date: Date; object: UInt8; number: UInt8; backupFile: String; outcome: VerifiedWrite.Outcome }`; `public enum SendLog { static func read(in folder: URL) -> [SendRecord]; static func append(_ record: SendRecord, in folder: URL) throws }` (file `sends.json`, newest first, at most 200); `AppModel.undoSend(_ record: SendRecord)`

- [ ] **Step 1: Write the failing tests** on a temporary folder: `appendKeepsNewestFirst`, `keepsAtMost200`, `damagedLogReadsAsEmpty` (file holds `not json` → `[]`, and a following append succeeds).
- [ ] **Step 2:** Run with `--filter SendLogTests`. Expected: FAIL.
- [ ] **Step 3: Implement** `SendLog`; append after every `verifiedSend`, also on failure. A failing append does not change the send's status.
- [ ] **Step 4: Implement `undoSend`:** parse the backup file with `ElektronSysEx.parse`, then `mayWrite`, `canTransfer`, read current, back up, `verifiedSend`. Missing or unreadable file: "Sicherung nicht gefunden. Nichts gesendet."
- [ ] **Step 5: History page:** a section "An den Rytm gesendet" above the versions, one row per record (date, object, outcome, button "Zurückholen", disabled when the file is missing), with a menu bar item "Letztes Senden zurückholen" and a shortcut. Seed two records for snapshots. Self-test check: "Read-only refuses to take back a send".
- [ ] **Step 6:** `./build.sh`, `tools/selftest.sh`, `tools/snap.sh`, `tools/grid-lint.sh`, `swift tools/check-layout.swift /tmp/Pulsrack-shots/*-layout.json`. Expected: PASS; look at History light and dark.
- [ ] **Step 7: Commit** `Sends appear in History and can be taken back`

### Task 4: Hardware check (with the user)

- [ ] **Step 1:** User saves the Rytm project, connects by USB and turns "Nur Lesen" off.
- [ ] **Step 2:** Send one Kit, one Pattern, one Sound. Expected each: "Gesendet und geprüft." If a good send reports a mismatch, stop, compare the two dumps and exclude only the bytes the device demonstrably changes itself.
- [ ] **Step 2b:** Send a Sound to track 2 and confirm it reports "gesendet und geprüft" (late answers are told apart by the track number the Rytm echoes; not yet seen on hardware).
- [ ] **Step 3:** "Zurückholen" for each. Expected: the Rytm sounds as before.
- [ ] **Step 4:** Set S-017, S-018, S-019 to `done` in `docs/STORIES.md` and note the result in `docs/HARDWARE_CAPABILITY_MATRIX.md`. Commit `Verified sending confirmed on the Rytm MKII`
