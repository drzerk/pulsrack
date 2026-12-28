import Synchronization
import CoreMIDI
import AppKit
import Foundation
import SwiftData
import PulsrackKit

/// Automated verification suite run via `tools/selftest.sh` on an isolated `/tmp` database.
@MainActor
enum SelfTest {
    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0

    static func runIfRequested(model: AppModel) {
        guard requested else { return }
        setvbuf(stdout, nil, _IOLBF, 0)
        guard Store.isOverridden else {
            print("SELFTEST refused: set APP_STORE to a file in /tmp")
            finish(code: 1)
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(0.4))
            let context = model.container.mainContext
            func kits() -> [KitDocument] { (try? context.fetch(FetchDescriptor<KitDocument>())) ?? [] }

            // Dark mode. The setting lives in the app's real defaults, so put it back.
            let savedMode = UserDefaults.standard.string(forKey: ThemeStore.modeKey)
            let theme = ThemeStore.shared
            let startMode = theme.mode
            theme.mode = .dark
            let wentDark = NSApp.appearance?.name == .darkAqua
                && UserDefaults.standard.string(forKey: ThemeStore.modeKey) == "dark"
            theme.toggleDarkMode()
            let wentLight = theme.mode == .light && NSApp.appearance?.name == .aqua
            theme.mode = .system
            check("Dark mode switches, toggles back, and System follows the Mac", wentDark && wentLight && NSApp.appearance == nil)
            theme.mode = startMode
            UserDefaults.standard.set(savedMode, forKey: ThemeStore.modeKey)

            let before = kits().count
            model.createNewKit(name: "SelfTest 808")
            check("New Kit inserts a KitDocument", kits().count == before + 1)
            check("Active Kit has 12 tracks", model.liveKit.tracks.count == 12)

            // OS 1.70 machine switch & Undo
            model.setMachine(.syRaw, forTrack: 1)
            check("Track 1 switches to OS 1.70 SY Raw", model.liveKit.tracks[0].machine == .syRaw)
            model.undo()
            check("Undo restores previous Track 1 machine", model.liveKit.tracks[0].machine == .bdHard)

            // Locks + Flavor + Resonance Cap
            model.toggleTrackLock(1)
            let lockedBD = model.liveKit.tracks[0]
            model.selectedFlavor = .dirty
            model.rollSelectedFlavor()
            check("Locked Track 1 stays untouched by Roll Flavor", model.liveKit.tracks[0] == lockedBD)
            let maxRes = model.liveKit.tracks.dropFirst().compactMap { $0.sound.filterPage[short: "RES"]?.value }.max() ?? 0
            check("Filter Resonance safety cap holds (<= 74)", maxRes <= 74)

            // Snapshot capture & Morph
            model.toggleTrackLock(1) // unlock Track 1
            model.liveKit.tracks[0].level = 40
            model.captureSnapshot(slot: 0)
            model.liveKit.tracks[0].level = 120
            model.captureSnapshot(slot: 1)
            model.liveBank.slotA = 0
            model.liveBank.slotB = 1
            model.scrubMorph(to: 0.5)
            check("Snapshot Morph 50% interpolates Track 1 level to 80", model.liveKit.tracks[0].level == 80)

            // Performance Commit
            model.randomizePerformances()
            model.liveKit.performances[0].entries = [
                RytmMacroEntry(trackIndex: 1, destinationCode: RytmDestination.filterFrequency.rawValue, value: -30),
            ]
            let frqBefore = model.liveKit.tracks[1].sound.filterPage[short: "FRQ"]?.value ?? 127
            model.liveKit.performances[0].depth = 127
            model.commitPerformancesToKit()
            let frqAfter = model.liveKit.tracks[1].sound.filterPage[short: "FRQ"]?.value ?? 127
            check("Commit Performances bakes offset and zeroes fader", frqAfter == max(0, frqBefore - 30) && model.liveKit.performances[0].depth == 0)

            // Pattern Euclidean & Dilla Humanize
            model.selectedTrackNumber = 9
            model.livePattern.tracks[8].euclideanPulses = 5
            model.livePattern.tracks[8].euclideanSteps = 16
            model.applyEuclideanToSelectedTrack()
            check("Euclidean 5/16 sets 5 active trigs on Track 9", model.livePattern.tracks[8].activeTrigCount == 5)

            // Analog Four + Cross-Project Transfer + Embedded AI Conductor check
            model.rollA4Flavor(.acid303)
            check("Analog Four Acid 303 flavor updates A4 Kit", !model.liveA4Kit.tracks.isEmpty)

            let beforeBSlots = model.projectB.populatedSlotCount
            model.selectedSlotA = 0
            model.selectedSlotB = 20 // B05
            model.transferProjectSlotAtoB(move: false)
            check("Cross-Project transfer copies Pattern + linked Rytm & A4 Kits to Project B", model.projectB.populatedSlotCount == beforeBSlots + 1)

            let aiTurn = AICoPilotController.shared.executeSmartLocalConductor(
                prompt: "136 BPM Acid Techno in C Phrygian",
                model: model,
                notePrefix: ""
            )
            check("Embedded AI Conductor programs BPM, Scale, Rytm & A4", Int(model.livePattern.bpm) == 136 && model.musicalScale == .phrygian && !aiTurn.toolBadges.isEmpty)

            // Live-act logic
            model.replacePattern(GeneratorEngine.applyGroove(.techno, to: RytmPattern(name: "Idee"), seed: 5), "Reset")
            let idea = model.livePattern
            let built = model.buildSetFromCurrent(title: "Probe")
            check("A live set is built from one idea and the idea stays", built?.entries.count == LiveArc.phases.count && model.livePattern == idea
                  && built?.entries.allSatisfy { LiveArc.playing($0.pattern).isSubset(of: LiveArc.playing(idea)) } == true)
            let waves = model.buildSetFromCurrent(arc: .waves)
            check("A waves set has its parts with lengths and times", waves?.entries.count == LiveArc.waves.count
                  && waves?.entries.first?.note.hasPrefix("64 Takte, ab 0:00.") == true)
            let kitCount = kits().count
            let ran = AICoPilotController.shared.run([
                ["command": "kits delete", "args": ["id": kits().first?.agentID ?? "", "yes": "true"]],
                ["command": "set add", "args": ["title": "Zugabe"]],
            ], model: model)
            check("The co-pilot cannot delete, but can add to a set", kits().count == kitCount && ran == ["gesperrt: kits delete", "set add"]
                  && model.activeSetlist?.entries.last?.title == "Zugabe")
            let brief = CoPilotBrief.text(request: "härter", state: "S", style: "dunkel", examples: [],
                                          history: [AIChatTurn(role: .user, text: "bau Acid")], review: [])
            check("The co-pilot is told the style and what was said before", brief.contains("dunkel") && brief.contains("bau Acid") && brief.hasSuffix("härter"))

            // Pattern page tools
            model.replacePattern(GeneratorEngine.applyGroove(.techno, to: RytmPattern(name: "Tools"), seed: 5), "Reset")
            model.selectedTrackNumber = 1
            model.patternEditAllTracks = false
            let beforeEdit = model.livePattern
            model.editPattern(.double, "Double")
            let doubled = model.livePattern.tracks[0].length == 32 && model.livePattern.tracks[1] == beforeEdit.tracks[1]
            model.undo()
            check("Pattern edit works on the selected Track only and Undo restores it", doubled && model.livePattern == beforeEdit)
            model.fillPatternSnapshots()
            model.storePatternSnapshots(inBank: 7)
            check("Fill Snaps and Snaps → Bank store 12 Patterns", model.occupiedSlots(inBank: 7) == 12)
            model.editPattern(.clearAll, "Clear")
            model.loadPattern(fromSlot: 7 * 16)
            check("A stored slot loads back as the live Pattern", model.livePattern.tracks == beforeEdit.tracks)

            // Scene and Performance tools
            model.replaceKit(MacroTools.apply(.clear, to: .scenes, in: model.liveKit), "Clear")
            for i in model.liveKit.scenes.indices { model.liveKit.scenes[i].isLocked = false }
            model.replaceKit(MacroTools.apply(.clear, to: .scenes, in: model.liveKit), "Clear")
            model.replaceKit(MacroTools.add(2, to: .scenes, pad: 0, track: 0, in: model.liveKit), "Add")
            let added = model.liveKit.scenes[0].entries
            model.moveMacroEntry(.scenes, added[0], from: 0, to: 4)
            check("A Scene entry moves to another pad", model.liveKit.scenes[0].entries.count == 1 && model.liveKit.scenes[4].entries.count == 1)
            model.toggleMacroPadLock(.scenes, 5)
            model.moveMacroEntry(.scenes, model.liveKit.scenes[0].entries[0], from: 0, to: 5)
            check("Moving onto a locked pad keeps the entry", model.liveKit.scenes[0].entries.count == 1 && model.liveKit.scenes[5].entries.isEmpty)
            model.toggleMacroPadLock(.scenes, 5)

            // Kit tools
            let beforeTool = model.liveKit
            model.selectedTrackNumber = 1
            model.allTracksLink = false
            model.runTrackTool(.reset, "Reset")
            let onlyFirst = model.liveKit.tracks[1] == beforeTool.tracks[1]
            model.runKitTool(.noScenes, "Clear Scenes")
            check("Reset touches one Track; No SCN clears unlocked Scenes", onlyFirst && model.liveKit.scenes.filter { !$0.isLocked }.allSatisfy { $0.entries.isEmpty })

            // Live page
            let patternBefore = model.livePattern
            model.loadKit(fromSlot: 1)
            check("Kit bank loads the Kit and leaves the Pattern", model.liveKit.name == "Sub Bunker" && model.livePattern == patternBefore)
            let levels = model.liveKit.tracks.map(\.level)
            model.nudgeLive(nil, by: -6, "Volume Down")
            model.undo()
            check("Vol Down can be undone", model.liveKit.tracks.map(\.level) == levels)

            // Analog Four screen
            model.selectedA4TrackNumber = 2
            model.a4AllTracks = false
            let beforeA4 = model.liveA4Kit
            model.runA4Recipe(.noise)
            let shaped = model.liveA4Kit.tracks[1].value("noi.lev") == 110 && model.liveA4Kit.tracks[0] == beforeA4.tracks[0]
            model.undo()
            check("A4 recipe shapes the selected Track and Undo restores it", shaped && model.liveA4Kit == beforeA4)
            model.fillA4Snapshots()
            model.morphA4(to: 1)
            check("A4 snapshots fill and morph", model.a4Snapshots.allSatisfy { $0 != nil })

            // Device dumps: a received Kit loads, export builds on it, Undo returns.
            check("No .syx export before a device Kit was seen", model.liveKitSysEx() == nil)
            if let blank = RytmDeviceKit(raw: [UInt8](repeating: 0, count: 2610)) {
                var wire = RytmKit(name: "WIRE KIT")
                wire.tracks[0].sound.filterPage[short: "FRQ"]?.value = 33
                let nameBefore = model.liveKit.name
                let dump = ElektronSysEx.Dump(object: .kit, isWorking: true, number: 0, raw: blank.writing(wire).raw)
                model.handleReceivedSysEx(ElektronSysEx.encode(dump))
                check("A Kit sent by the Rytm loads", model.liveKit.name == "WIRE KIT"
                    && model.liveKit.tracks[0].sound.filterPage[short: "FRQ"]?.value == 33)
                check("The export is a real dump of the live Kit",
                      model.liveKitSysEx().flatMap(ElektronSysEx.parse) == dump)
                let backup = try? model.backUp(dump)
                check("A backup file is written beside the store",
                      backup.map { FileManager.default.fileExists(atPath: $0.path) && $0.path.contains("/tmp/") } ?? false)
                model.undo()
                check("Undo returns to the Kit before the dump", model.liveKit.name == nameBefore)
            }

            // Sound Pool
            model.selectedTrackNumber = 1
            model.liveKit.tracks[0].machine = .bdHard
            model.liveKit.tracks[0].sound.name = "POOL KICK"
            model.liveKit.tracks[0].sound.filterPage[short: "FRQ"]?.value = 21
            let soundsBefore = model.allSounds().count
            model.saveTrackAsSound()
            model.saveTrackAsSound()
            check("A track's Sound is saved to the pool once", model.allSounds().count == soundsBefore + 1)
            model.liveKit.tracks[1].level = 33
            model.selectedTrackNumber = 2
            model.loadSelectedSound()
            check("A pool Sound loads onto another track and keeps its level",
                  model.liveKit.tracks[1].sound.name == "POOL KICK" && model.liveKit.tracks[1].level == 33
                      && model.liveKit.tracks[1].sound.filterPage[short: "FRQ"]?.value == 21)
            model.selectedTrackNumber = 10
            let hat = model.liveKit.tracks[9]
            model.loadSelectedSound()
            check("A kick does not load onto the open hat", model.liveKit.tracks[9] == hat)
            if let presetPath = ProcessInfo.processInfo.environment["PULSRACK_SEED_PRESETS"],
               !presetPath.isEmpty,
               FileManager.default.isReadableFile(atPath: presetPath) {
                let presetFolder = URL(fileURLWithPath: presetPath)
                let had = model.allSounds().count
                model.importSounds(from: [presetFolder])
                let now = model.allSounds().count
                model.importSounds(from: [presetFolder])
                check("A folder of .arsnd presets imports once", now > had && model.allSounds().count == now, model.statusMessage)
            }

            // Recording
            model.recorder.refresh()
            check("Recording names MIDI channels after the tracks", model.midiTrackName(1) == "2 SD" && model.midiTrackName(12) == "FX")
            check("Test takes stay beside the test store", Recorder.takesFolder.path.contains("/tmp/"))

            // Auto Mix
            for i in model.liveKit.tracks.indices { model.liveKit.tracks[i].level = 100; model.liveKit.tracks[i].isLocked = false }
            model.liveKit.isLocked = false
            model.applyMix(AutoMix.balance(model.liveKit, measured: [1: -12, 2: -6], profile: .club))
            let mixed = model.liveKit.tracks[1].level
            model.undo()
            check("Auto Mix turns a loud snare down and Undo brings it back", mixed < 100 && model.liveKit.tracks[1].level == 100)

            // Versions
            model.liveKit.isLocked = false
            model.liveKit.tracks[2].level = 51
            model.keepVersion(kit: model.liveKit, reason: "test")
            check("An unchanged Kit is not kept twice", !model.keepVersion(kit: model.liveKit, reason: "test"))
            let version = model.versions(of: model.liveKit.id).first
            model.liveKit.tracks[2].level = 99
            model.liveKit.tracks[3].level = 98
            if let version { model.restore(version, track: 3) }
            check("History restores one track and leaves the others", model.liveKit.tracks[2].level == 51 && model.liveKit.tracks[3].level == 98)

            // Library
            model.saveCurrentPatternToLibrary()
            if let id = model.librarySelection { model.updateLibraryItem(id, title: "Zeta Groove", tags: "peaktime", rating: 5, favorite: true) }
            model.librarySearch = "zeta peaktime"
            model.libraryMinRating = 5
            let found = model.libraryRows()
            check("The library finds by name and tag together", found.count == 1 && found.first?.kind == .pattern)
            model.librarySearch = ""
            model.libraryMinRating = 0

            // Setlist
            model.createSetlist()
            model.liveKit.tracks[0].level = 61
            model.addCurrentToSetlist()
            model.liveKit.tracks[0].level = 62
            model.addCurrentToSetlist()
            model.setEntrySelection = nil
            model.stepSetlist(1)
            let first = model.liveKit.tracks[0].level
            model.stepSetlist(1)
            check("A set steps through its own copies", first == 61 && model.liveKit.tracks[0].level == 62)

            // Session
            model.midiProfile.sysexPacingMs = 77
            model.projectA.name = "Session Check"
            model.saveSession()
            model.midiProfile.sysexPacingMs = 40
            model.projectA.name = "changed"
            check("The session brings back MIDI settings and projects",
                  model.restoreSession() && model.midiProfile.sysexPacingMs == 77 && model.projectA.name == "Session Check")

            // Backup
            do {
                let file = try model.writeBackup()
                let count = kits().count
                if let doc = kits().first { model.container.mainContext.delete(doc); try model.container.mainContext.save() }
                model.restoreBackup(file)
                let back = kits().count
                model.restoreBackup(file)
                check("A backup brings back a deleted Kit and adds nothing twice", back == count && kits().count == count, "\(count) \(back) \(kits().count)")
            } catch {
                check("A backup can be written", false, error.localizedDescription)
            }

            // MIDI import and plugins, with Apple's own Audio Units rendered offline.
            let midiURL = Store.url.deletingLastPathComponent().appending(path: "Pulsrack-selftest-beat.mid")
            try? MIDIFile.data(events: [
                .init(time: 0, bytes: [0x99, 36, 110]), .init(time: 0.1, bytes: [0x89, 36, 0]),
                .init(time: 0.5, bytes: [0x99, 38, 90]), .init(time: 0.6, bytes: [0x89, 38, 0]),
            ], bpm: 120).write(to: midiURL)
            model.livePattern = RytmPattern(name: "Empty")
            model.importMIDI(midiURL)
            check("A dropped drum file lands on the drum tracks",
                  model.livePattern.tracks[0].steps[0].isEnabled && model.livePattern.tracks[1].steps[4].isEnabled)
            model.assignClip(midiURL, channel: 0)
            check("A track on the Plugins page takes a MIDI file", model.rack.channels[0].clip?.notes.count == 2)
            let synth = PluginRack.components(instruments: true).first { $0.name.localizedCaseInsensitiveContains("DLSMusicDevice") }
            let delay = PluginRack.components(instruments: false).first { $0.manufacturerName == "Apple" && $0.name.localizedCaseInsensitiveContains("AUDelay") }
            if let synth, let delay {
                let a = await model.rack.setPlugin(synth, in: RackSlot(channel: 0, slot: 0))
                let b = await model.rack.setPlugin(delay, in: RackSlot(channel: 0, slot: 1))
                let peak = await model.rack.renderPeak(channel: 0, note: 60)
                check("An instrument and an effect load on a track and sound", a && b && peak > 0.001, "\(a) \(b) \(peak) \(model.rack.message)")
                await model.rack.setPlugin(nil, in: RackSlot(channel: 0, slot: 0))
                await model.rack.setPlugin(nil, in: RackSlot(channel: 0, slot: 1))
            } else {
                check("Apple's Audio Units are found", false)
            }

            // Undo after loading from the library must not write into the loaded Kit.
            let undoA = KitDocument(kit: RytmKit(name: "Undo A")), undoB = KitDocument(kit: RytmKit(name: "Undo B"))
            context.insert(undoA)
            context.insert(undoB)
            try? context.save()
            model.loadKitDocument(undoA)
            model.loadLibraryItem(undoB.persistentModelID)
            model.undo()
            check("Undo after a library load leaves both library Kits as they were",
                  model.liveKit.name == "Undo A" && undoB.decodedKit.name == "Undo B" && model.selectedKitDocID == undoA.persistentModelID,
                  "\(model.liveKit.name) \(undoB.decodedKit.name)")
            model.redo()
            check("Redo goes back to the loaded Kit", model.liveKit.name == "Undo B" && undoA.decodedKit.name == "Undo A")

            // A late answer
            if let blank = RytmDeviceKit(raw: [UInt8](repeating: 0, count: 2610)) {
                model.lateAnswers = [LateAnswer(object: .kit, isWorking: true, number: 0, until: .now + 60)]
                let kept = model.liveKit.name
                let late = ElektronSysEx.encode(.init(object: .kit, isWorking: true, number: 0, raw: blank.writing(RytmKit(name: "TOO LATE")).raw))
                model.handleReceivedSysEx(late)
                check("A late answer changes nothing", model.liveKit.name == kept)
                model.handleReceivedSysEx(late)
                check("A dump sent afterwards loads again", model.liveKit.name == "TOO LATE")
                model.undo()
            }

            // Old numbering in the database
            var aged = RytmKit(name: "Aged")
            var destination = aged.tracks[0].sound.lfoPage[short: "DST"]!
            destination.maxValue = 32
            destination.value = 9
            aged.tracks[0].sound.lfoPage[short: "DST"] = destination
            let agedDoc = KitDocument(kit: aged)
            context.insert(agedDoc)
            try? context.save()
            let backupsBefore = model.backupFiles().count
            model.upgradeStoredKits()
            let stored = try? JSONDecoder().decode(RytmKit.self, from: agedDoc.payloadJSON)
            check("Old Kits are converted once, after a backup",
                  stored?.needsUpgrade == false && stored?.tracks[0].sound.lfoPage[short: "DST"]?.value == 8 && model.backupFiles().count > backupsBefore)

            // The rack keeps its input
            model.recorder.isNeededByRack = true
            model.recorder.stopMonitoring()
            check("Pages cannot close the input the rack uses", model.recorder.isNeededByRack)
            model.recorder.isNeededByRack = false

            // Read-only and the device search, against a stand-in device.
            check("A test store starts in read-only mode", model.midiReadOnly)
            model.statusMessage = ""
            model.pushKitToRytmWorkbuffer()
            check("Read-only refuses to send a Kit and says why", model.statusMessage == AppModel.readOnlyRefusal && !model.isSysExBusy)
            model.statusMessage = ""
            model.undoSend(SendRecord(object: ElektronSysEx.Object.kit.rawValue, number: 0, backupFile: "none.syx", outcome: .verified))
            check("Read-only refuses to take back a send", model.statusMessage == AppModel.readOnlyRefusal && !model.isSysExBusy)
            let liveBefore = model.liveKit
            var unasked = [UInt8](repeating: 0, count: 2610)
            unasked[3] = 6
            model.isSysExBusy = true
            model.statusMessage = ""
            model.handleReceivedSysEx(ElektronSysEx.encode(ElektronSysEx.Dump(object: .kit, isWorking: true, number: 0, raw: unasked)))
            check("A dump nobody asked for is ignored during a transfer",
                  model.liveKit == liveBefore && model.statusMessage == "Während einer Übertragung empfangen. Nichts geändert.")
            model.isSysExBusy = false
            await checkSending(model, check)
            let port = MIDIEndpointDescriptor(id: 7, name: "Elektron Analog Rytm MKII", isOverbridgePort: false)
            await model.discover(inputs: [port], outputs: [port]) { _, _, _ in nil }
            check("A silent port stays unconfirmed",
                  model.discoveredDevices?.count == 1 && model.discoveredDevices?.first?.isConfirmed == false && !model.isSysExBusy)
            check("The hardware profile is written beside the test store",
                  FileManager.default.fileExists(atPath: model.hardwareProfileURL.path) && model.hardwareProfileURL.path.contains("/tmp/"))

            // Transport while locked.
            model.statusMessage = ""
            model.startSequencers()
            check("Read-only refuses Start", model.statusMessage == AppModel.readOnlyRefusal)
            model.statusMessage = ""
            model.selectPattern(2)
            check("Read-only refuses a pattern change", model.patternSlot == nil && model.statusMessage == AppModel.readOnlyRefusal)
            model.clockMaster = true
            await model.transportQueue?.value
            check("No clock runs while locked", !model.transportState.isClockRunning)
            model.clockMaster = false
            model.setTempo(400)
            check("Tempo stays in range for both patterns", model.livePattern.bpm == 300 && model.liveA4Pattern.bpm == 300)
            model.setTempo(136)

            // Optional local archive import verification (set PULSRACK_TEST_ARCHIVE=/path/to/Collider.imazingapp)
            if let archivePath = ProcessInfo.processInfo.environment["PULSRACK_TEST_ARCHIVE"],
               !archivePath.isEmpty,
               FileManager.default.isReadableFile(atPath: archivePath) {
                model.importColliderArchive(from: URL(fileURLWithPath: archivePath))
                check("Archive import loads Kits into library", !kits().isEmpty)
            }

            // The transport against a destination of the test's own, and quitting while the clock runs.
            // The Rytm output is cleared first, so nothing can reach a connected instrument.
            let sink = TestSink()
            model.midiProfile.selectedOutputID = nil
            model.a4MIDIOutputID = sink.id
            model.midiReadOnly = false
            model.clockMaster = true
            model.startSequencers()
            await model.transportQueue?.value
            try? await Task.sleep(for: .milliseconds(300))
            check("Start and clock reach the destination", sink.count(0xFA) == 1 && sink.count(0xF8) > 5)
            model.selectPattern(2)
            await model.transportQueue?.value
            try? await Task.sleep(for: .milliseconds(100))
            check("A pattern change goes out", sink.count(0xCD) == 1)
            model.midiReadOnly = true
            await model.transportQueue?.value
            try? await Task.sleep(for: .milliseconds(300))
            let clocks = sink.count(0xF8)
            try? await Task.sleep(for: .milliseconds(200))
            check("Locking stops the sequencers and ends the clock", sink.count(0xFC) == 1 && sink.count(0xF8) == clocks && !model.transportState.isPlaying)
            model.midiReadOnly = false
            await model.transportQueue?.value
            check("The clock comes back after unlocking, without a Start", model.transportState.isClockRunning && !model.transportState.isPlaying)

            // The show for both instruments, the Four played along with the clock.
            model.midiReadOnly = true
            await model.transportQueue?.value
            let show = model.buildShowFromCurrent()
            let entries = show?.entries ?? []
            check("A show builds with Four parts and lengths", entries.count > 20 && entries.allSatisfy { $0.a4Pattern != nil && ($0.bars ?? 0) > 0 })
            if entries.count > 4 {
                model.loadSetEntry(entries[4].id)
                check("Loading a part shows its Four Pattern", model.liveA4Pattern.tracks == entries[4].a4Pattern?.tracks)
                let notes = sink.count(0x90)
                model.sendFourSounds()
                check("Four sounds are refused while locked", model.statusMessage == AppModel.readOnlyRefusal)
                model.midiReadOnly = false
                model.playsFour = true
                model.startSequencers()
                await model.transportQueue?.value
                try? await Task.sleep(for: .milliseconds(1200))
                check("Pulsrack plays the Four along with the clock", sink.count(0x90) > notes && model.songBar != nil)
                model.stopSequencers()
                await model.transportQueue?.value
                try? await Task.sleep(for: .milliseconds(200))
                let after = sink.count(0x90)
                try? await Task.sleep(for: .milliseconds(300))
                check("Stop silences the Four", sink.count(0x90) == after && sink.count(0x80) > 0)
            }

            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    private static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    static func finish(code: Int32) {
        exitCode = code
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        NSApp.terminate(nil)
    }
}

/// A Rytm made of memory: it answers requests and keeps what is written.
@MainActor final class StandInRytm {
    var kit = [UInt8](repeating: 0, count: 2610)
    var sound: [UInt8] = [0xBE, 0xEF, 0xBA, 0xCE] + [UInt8](repeating: 0, count: 158)
    var writes = 0

    func take(_ data: Data, into model: AppModel) {
        if let dump = ElektronSysEx.parse(data) {
            writes += 1
            if dump.object == .kit { kit = dump.raw } else { sound = dump.raw }
            return
        }
        let bytes = [UInt8](data)
        guard bytes.count > 9, let object = ElektronSysEx.Object(rawValue: bytes[6] &- 0x68) else { return }
        let answer = ElektronSysEx.Dump(object: object, isWorking: true, number: bytes[9], raw: object == .kit ? kit : sound)
        Task { model.handleReceivedSysEx(ElektronSysEx.encode(answer)) }
    }

    /// As if someone turned a knob on the device.
    func turnKnob() { kit[kit.count - 1] &+= 1; sound[sound.count - 1] &+= 1 }
}

/// Sending, against the stand-in: nothing here reaches a real device.
@MainActor private func checkSending(_ model: AppModel, _ check: (String, Bool, String) -> Void) async {
    let rytm = StandInRytm()
    model.remember(nil, for: ElektronSysEx.Object.kit.title)
    let output = model.midiProfile.selectedOutputID, input = model.midiProfile.selectedInputID
    model.standIn = { rytm.take($0, into: model); return true }
    model.midiProfile.selectedOutputID = 7
    model.midiProfile.selectedInputID = 7
    model.midiReadOnly = false
    func settle() async { while model.isSysExBusy { try? await Task.sleep(for: .milliseconds(50)) } }

    model.pushKitToRytmWorkbuffer()
    model.pushKitToRytmWorkbuffer()
    check("A second send while one runs is refused", model.isSysExBusy, "")
    await settle()
    check("A send is read back and confirmed", model.statusMessage.hasSuffix("gesendet und geprüft. Vorher gesichert.") && rytm.writes == 1, "")

    rytm.turnKnob()
    let locked = model.liveKit.isLocked
    model.liveKit.isLocked = true
    model.requestKitFromRytmWorkbuffer()
    await settle()
    model.liveKit.isLocked = false
    model.liveKit.tracks[0].level = model.liveKit.tracks[0].level == 50 ? 51 : 50
    model.overwriteQuestion = nil
    model.pushKitToRytmWorkbuffer()
    await settle()
    check("A Kit fetched into a locked one is not counted as seen", model.overwriteQuestion == .kit && rytm.writes == 1, "")
    model.liveKit.isLocked = locked
    model.overwriteQuestion = nil

    model.addSounds([PoolSound(track: model.liveKit.tracks[0], origin: "Selbsttest")])
    model.selectedTrackNumber = 1
    model.selectedSoundID = model.allSounds().first { $0.sound?.fits(model.selectedDrumTrack.role) == true }?.persistentModelID
    model.sendSelectedSoundToRytm()
    await settle()
    let writes = rytm.writes
    rytm.turnKnob()
    if var other = model.selectedSound?.sound {
        other.name = "ANDERS"
        model.sendSound(other, toTrack: 1)
    }
    await settle()
    check("A Sound changed on the Rytm is not overwritten without asking", model.overwriteQuestion == .sound && rytm.writes == writes, "")
    model.sendAnyway(.sound)
    await settle()
    check("Saying yes sends the Sound", rytm.writes == writes + 1, "")

    model.overwriteQuestion = nil
    model.midiReadOnly = true
    model.standIn = nil
    model.midiProfile.selectedOutputID = output
    model.midiProfile.selectedInputID = input
}

/// A MIDI destination of the self-test's own, standing where an instrument would.
nonisolated final class TestSink: Sendable {
    private final class Store: Sendable {
        let bytes = Mutex<[UInt8]>([])
    }

    private let store = Store()
    let id: Int32

    init() {
        var client: MIDIClientRef = 0
        MIDIClientCreateWithBlock("PulsrackSelfTest" as CFString, &client, nil)
        var endpoint: MIDIEndpointRef = 0
        let store = store
        MIDIDestinationCreateWithProtocol(client, "Pulsrack Self-Test" as CFString, ._1_0, &endpoint) { list, _ in
            for packet in list.unsafeSequence() {
                for word in packet.words() where word >> 28 == 1 || word >> 28 == 2 {
                    store.bytes.withLock { $0.append(UInt8(word >> 16 & 0xFF)) }
                }
            }
        }
        var uid: Int32 = 0
        MIDIObjectGetIntegerProperty(endpoint, kMIDIPropertyUniqueID, &uid)
        id = uid
    }

    func count(_ status: UInt8) -> Int { store.bytes.withLock { $0.filter { $0 == status }.count } }
}
