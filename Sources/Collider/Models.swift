import AppKit
import Foundation
import SwiftData
import SwiftUI
import ColliderKit

@Model
final class KitDocument {
    var uuid: UUID = UUID()
    var title: String
    var summary: String = ""
    var payloadJSON: Data = Data()
    var isFavorite: Bool = false
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    init(kit: RytmKit, isFavorite: Bool = false) {
        self.uuid = kit.id
        self.title = kit.name
        self.summary = kit.machineSummary
        self.payloadJSON = (try? JSONEncoder().encode(kit)) ?? Data()
        self.isFavorite = isFavorite
        self.createdAt = Date.now
        self.updatedAt = Date.now
    }

    var decodedKit: RytmKit {
        get {
            (try? JSONDecoder().decode(RytmKit.self, from: payloadJSON)) ?? RytmKit(id: uuid, name: title)
        }
        set {
            title = newValue.name
            summary = newValue.machineSummary
            payloadJSON = (try? JSONEncoder().encode(newValue)) ?? Data()
            updatedAt = Date.now
        }
    }
}

@Model
final class SnapshotBankDocument {
    var uuid: UUID = UUID()
    var title: String
    var occupiedSlots: Int = 0
    var payloadJSON: Data = Data()
    var createdAt: Date = Date.now

    init(bank: RytmSnapshotBank) {
        self.uuid = bank.id
        self.title = bank.name
        self.occupiedSlots = bank.occupiedCount
        self.payloadJSON = (try? JSONEncoder().encode(bank)) ?? Data()
        self.createdAt = Date.now
    }

    var decodedBank: RytmSnapshotBank {
        get {
            (try? JSONDecoder().decode(RytmSnapshotBank.self, from: payloadJSON)) ?? RytmSnapshotBank(id: uuid, name: title)
        }
        set {
            title = newValue.name
            occupiedSlots = newValue.occupiedCount
            payloadJSON = (try? JSONEncoder().encode(newValue)) ?? Data()
        }
    }
}

@Model
final class PatternDocument {
    var uuid: UUID = UUID()
    var title: String
    var bpm: Double = 128.0
    var payloadJSON: Data = Data()
    var createdAt: Date = Date.now

    init(pattern: RytmPattern) {
        self.uuid = pattern.id
        self.title = pattern.name
        self.bpm = pattern.bpm
        self.payloadJSON = (try? JSONEncoder().encode(pattern)) ?? Data()
        self.createdAt = Date.now
    }

    var decodedPattern: RytmPattern {
        get {
            (try? JSONDecoder().decode(RytmPattern.self, from: payloadJSON)) ?? RytmPattern(id: uuid, name: title, bpm: bpm)
        }
        set {
            title = newValue.name
            bpm = newValue.bpm
            payloadJSON = (try? JSONEncoder().encode(newValue)) ?? Data()
        }
    }
}

/// Primary workspaces. Snapshot mode automatically walks through every case in Light and Dark mode.
enum SidebarItem: String, CaseIterable, Identifiable {
    case kit
    case pattern
    case scenes
    case mixer
    case snapshots

    var id: String { rawValue }

    var title: String {
        switch self {
        case .kit: "Kit & Voices"
        case .pattern: "Pattern & Euclidean"
        case .scenes: "Scenes & Perf"
        case .mixer: "Mixer, FX & XY"
        case .snapshots: "Snapshots & Library"
        }
    }

    var shortTitle: String {
        switch self {
        case .kit: "Kit"
        case .pattern: "Pattern"
        case .scenes: "Scenes"
        case .mixer: "Mixer & FX"
        case .snapshots: "Snapshots"
        }
    }

    var symbol: String {
        switch self {
        case .kit: "slider.horizontal.below.square.filled.and.square"
        case .pattern: "square.grid.4x3.fill"
        case .scenes: "circle.grid.3x3.fill"
        case .mixer: "slider.vertical.3"
        case .snapshots: "square.stack.3d.up.fill"
        }
    }

    var shortcutKey: KeyEquivalent {
        switch self {
        case .kit: "1"
        case .pattern: "2"
        case .scenes: "3"
        case .mixer: "4"
        case .snapshots: "5"
        }
    }
}

/// Physical Analog Rytm MKII pad matrix modes (`TRK`, `MUTE`, `CHROM`, `SCENE`, `PERF`, `LINK`).
enum HardwarePadMode: String, CaseIterable, Identifiable {
    case track = "TRK"
    case mute = "MUTE"
    case chromatic = "CHROM"
    case scene = "SCENE"
    case perf = "PERF"
    case link = "LINK"

    var id: String { rawValue }
}

/// Pad strip play modes.
enum PadPlayMode: String, CaseIterable, Identifiable {
    case pads = "12 Pads"
    case link = "Pad Link"
    case chromatic = "Chromatic"

    var id: String { rawValue }
}

/// Focused parameter for the Right Inspector.
struct SelectedParamFocus: Equatable {
    var trackNumber: Int // 1..12 or 13 for Master FX
    var pageKind: RytmPageKind
    var paramIndex: Int
}

/// Menu state bridge so SwiftUI Commands stay reactive (`swift-swiftui` rule).
@MainActor
final class MenuState: ObservableObject {
    static let shared = MenuState()
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false

    func update(canUndo: Bool, canRedo: Bool) {
        if self.canUndo != canUndo { self.canUndo = canUndo }
        if self.canRedo != canRedo { self.canRedo = canRedo }
    }
}

/// Shared studio state across workspaces, persistent pad bar, inspector, and CoreMIDI.
@Observable
final class AppModel {
    let container: ModelContainer
    var sidebar: SidebarItem? = .kit
    var showInspector: Bool = true
    var selectedKitDocID: PersistentIdentifier?

    // Live working buffers
    var liveKit: RytmKit = RytmKit(name: "Init Kit")
    var livePattern: RytmPattern = GeneratorEngine.applyGroove(.techno, to: RytmPattern(name: "Pattern A01"), seed: 1)
    var liveBank: RytmSnapshotBank = RytmSnapshotBank(name: "Session Snapshots")
    var morphPosition: Double = 0.0

    // Selection & generative options
    var activeHardwarePage: RytmPageKind = .synth
    var hardwarePadMode: HardwarePadMode = .track
    var activeSequencerBar: Int = 0
    var selectedTrackNumber: Int = 1
    var selectedStepIndex: Int = 0
    var selectedScenePadIndex: Int = 0
    var selectedPerfPadIndex: Int = 0
    var selectedParam: SelectedParamFocus? = SelectedParamFocus(trackNumber: 1, pageKind: .synth, paramIndex: 0)
    var allTracksLink: Bool = false
    var selectedFlavor: KitFlavor = .subs
    var flavorChangesMachines: Bool = true
    var limitFilterResonance: Bool = true
    var selectedGroove: GroovePreset = .techno

    // Pad strip & XY state
    var padMode: PadPlayMode = .pads
    var linkedTrackNumbers: Set<Int> = [1, 5]
    var chromaticOctave: Int = 0
    var xy1X: Double = 0.82
    var xy1Y: Double = 0.18
    var xy1Spring: Bool = false
    var xy2X: Double = 0.25
    var xy2Y: Double = 0.30
    var xy2Spring: Bool = true

    // MIDI & status
    var midiProfile: RytmMIDIProfile = RytmMIDIProfile()
    var midiOutputs: [MIDIEndpointDescriptor] = []
    var midiInputs: [MIDIEndpointDescriptor] = []
    var statusMessage: String = "Offline Studio Ready"
    var isSysExBusy: Bool = false
    var canUndo: Bool = false
    var canRedo: Bool = false

    /// Settings tab persistence
    var settingsTab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settings.tab") ?? "") ?? .general {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(settingsTab.rawValue, forKey: "settings.tab") } }
    }

    @ObservationIgnored private var undoHistory: [(RytmKit, RytmPattern)] = []
    @ObservationIgnored private var redoHistory: [(RytmKit, RytmPattern)] = []

    init(container: ModelContainer) {
        self.container = container
        // Seed initial Snapshot slots A & B so morphing works out of the box
        var slot0 = liveKit
        slot0.name = "Anchor Kit"
        let slot1 = GeneratorEngine.applyFlavor(.dirty, to: liveKit, limitFilterResonance: true, seed: 108)
        liveBank.slots[0] = slot0
        liveBank.slots[1] = slot1
    }

    var selectedTrack: RytmTrack {
        get {
            let idx = RytmParameter.clamp(selectedTrackNumber - 1, min: 0, max: 11)
            return liveKit.tracks[idx]
        }
        set {
            let idx = RytmParameter.clamp(selectedTrackNumber - 1, min: 0, max: 11)
            liveKit.tracks[idx] = newValue
        }
    }

    var selectedSequence: RytmTrackSequence {
        get {
            let idx = RytmParameter.clamp(selectedTrackNumber - 1, min: 0, max: 11)
            return livePattern.tracks[idx]
        }
        set {
            let idx = RytmParameter.clamp(selectedTrackNumber - 1, min: 0, max: 11)
            livePattern.tracks[idx] = newValue
        }
    }

    // MARK: - Undo / Redo History

    func pushUndoSnapshot() {
        undoHistory.append((liveKit, livePattern))
        if undoHistory.count > 40 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        canUndo = !undoHistory.isEmpty
        canRedo = false
    }

    func undo() {
        guard let prev = undoHistory.popLast() else { return }
        redoHistory.append((liveKit, livePattern))
        liveKit = prev.0
        livePattern = prev.1
        persistActiveKitIfBound()
        canUndo = !undoHistory.isEmpty
        canRedo = !redoHistory.isEmpty
        statusMessage = "Undid last change"
    }

    func redo() {
        guard let next = redoHistory.popLast() else { return }
        undoHistory.append((liveKit, livePattern))
        liveKit = next.0
        livePattern = next.1
        persistActiveKitIfBound()
        canUndo = !undoHistory.isEmpty
        canRedo = !redoHistory.isEmpty
        statusMessage = "Redid change"
    }

    // MARK: - Library Persistence & Import

    func bootstrapLibraryIfNeeded() {
        guard !Store.isOverridden else { return }
        let ctx = container.mainContext
        let count = (try? ctx.fetchCount(FetchDescriptor<KitDocument>())) ?? 0
        guard count == 0 else {
            if let first = (try? ctx.fetch(FetchDescriptor<KitDocument>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])))?.first {
                selectedKitDocID = first.id
                liveKit = first.decodedKit
            }
            if let bankDoc = (try? ctx.fetch(FetchDescriptor<SnapshotBankDocument>()))?.first {
                liveBank = bankDoc.decodedBank
            }
            return
        }

        // Automatically import the user's Collider.imazingapp if accessible, otherwise create starter kits
        let defaultArchive = URL(fileURLWithPath: "/Users/a/Documents/elektron collider/Collider.imazingapp")
        if FileManager.default.isReadableFile(atPath: defaultArchive.path),
           let imported = try? ColliderArchiveImporter.importFromURL(defaultArchive),
           !imported.kits.isEmpty {
            insertImportedResult(imported)
            return
        }

        let starter = RytmKit(name: "Init Rytm MKII")
        let doc = KitDocument(kit: starter)
        ctx.insert(doc)
        try? ctx.save()
        selectedKitDocID = doc.id
        liveKit = starter
    }

    func createNewKit(name: String = "New Kit") {
        pushUndoSnapshot()
        let kit = RytmKit(name: name)
        let doc = KitDocument(kit: kit)
        container.mainContext.insert(doc)
        try? container.mainContext.save()
        selectedKitDocID = doc.id
        liveKit = kit
        statusMessage = "Created \(kit.name)"
    }

    func duplicateActiveKit() {
        pushUndoSnapshot()
        var copy = liveKit
        copy.id = UUID()
        copy.name = "\(liveKit.name) Copy"
        let doc = KitDocument(kit: copy)
        container.mainContext.insert(doc)
        try? container.mainContext.save()
        selectedKitDocID = doc.id
        liveKit = copy
        statusMessage = "Duplicated \(copy.name)"
    }

    func loadKitDocument(_ doc: KitDocument) {
        selectedKitDocID = doc.id
        liveKit = doc.decodedKit
        statusMessage = "Loaded Kit: \(liveKit.name)"
    }

    func deleteKitDocument(_ doc: KitDocument) {
        let wasSelected = (selectedKitDocID == doc.id)
        container.mainContext.delete(doc)
        try? container.mainContext.save()
        if wasSelected {
            let remaining = (try? container.mainContext.fetch(FetchDescriptor<KitDocument>())) ?? []
            if let next = remaining.first {
                loadKitDocument(next)
            } else {
                selectedKitDocID = nil
            }
        }
    }

    func persistActiveKitIfBound() {
        guard let id = selectedKitDocID,
              let docs = try? container.mainContext.fetch(FetchDescriptor<KitDocument>()),
              let doc = docs.first(where: { $0.id == id }) else { return }
        doc.decodedKit = liveKit
        try? container.mainContext.save()
    }

    func importColliderArchive(from url: URL) {
        do {
            let result = try ColliderArchiveImporter.importFromURL(url)
            insertImportedResult(result)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func insertImportedResult(_ result: ColliderImportResult) {
        let ctx = container.mainContext
        var firstDoc: KitDocument?
        for kit in result.kits {
            let doc = KitDocument(kit: kit)
            ctx.insert(doc)
            if firstDoc == nil { firstDoc = doc }
        }
        for bank in result.snapshotBanks {
            let bDoc = SnapshotBankDocument(bank: bank)
            ctx.insert(bDoc)
        }
        if let firstBank = result.snapshotBanks.first {
            liveBank = firstBank
        }
        if let limit = result.limitMasterFilterResonance {
            limitFilterResonance = limit
        }
        try? ctx.save()
        if let firstDoc {
            selectedKitDocID = firstDoc.id
            liveKit = firstDoc.decodedKit
        }
        statusMessage = result.summary
    }

    // MARK: - Kit, Track, Parameter & Lock Mutations

    func setMachine(_ machine: RytmMachine, forTrack trackNum: Int) {
        pushUndoSnapshot()
        let idx = RytmParameter.clamp(trackNum - 1, min: 0, max: 11)
        liveKit.tracks[idx].machine = machine
        persistActiveKitIfBound()
        statusMessage = "T\(trackNum) \(liveKit.tracks[idx].role.code) → \(machine.name)"
    }

    func updateParameter(trackNumber: Int, pageKind: RytmPageKind, paramIndex: Int, newValue: Int) {
        if trackNumber == 13 {
            guard var page = liveKit.mfx.page(for: pageKind), page.parameters.indices.contains(paramIndex) else { return }
            page.parameters[paramIndex].setClamped(newValue)
            liveKit.mfx.setPage(page)
            sendParameterMIDI(page: pageKind, paramIndex: paramIndex, param: page.parameters[paramIndex], trackNumber: 13)
            persistActiveKitIfBound()
            return
        }

        let tIdx = RytmParameter.clamp(trackNumber - 1, min: 0, max: 11)
        guard var page = liveKit.tracks[tIdx].sound.page(for: pageKind),
              page.parameters.indices.contains(paramIndex) else { return }
        let oldVal = page.parameters[paramIndex].value
        page.parameters[paramIndex].setClamped(newValue)
        let delta = page.parameters[paramIndex].value - oldVal
        liveKit.tracks[tIdx].sound.setPage(page)
        sendParameterMIDI(page: pageKind, paramIndex: paramIndex, param: page.parameters[paramIndex], trackNumber: trackNumber)

        if allTracksLink && delta != 0 && pageKind != .synth {
            for otherIdx in liveKit.tracks.indices where otherIdx != tIdx && !liveKit.tracks[otherIdx].isLocked {
                guard var otherPage = liveKit.tracks[otherIdx].sound.page(for: pageKind),
                      !otherPage.isLocked,
                      otherPage.parameters.indices.contains(paramIndex),
                      !otherPage.parameters[paramIndex].isLocked else { continue }
                otherPage.parameters[paramIndex].setClamped(otherPage.parameters[paramIndex].value + delta)
                liveKit.tracks[otherIdx].sound.setPage(otherPage)
                sendParameterMIDI(
                    page: pageKind,
                    paramIndex: paramIndex,
                    param: otherPage.parameters[paramIndex],
                    trackNumber: otherIdx + 1
                )
            }
        }
        persistActiveKitIfBound()
    }

    func toggleParameterLock(trackNumber: Int, pageKind: RytmPageKind, paramIndex: Int) {
        if trackNumber == 13 {
            guard var page = liveKit.mfx.page(for: pageKind), page.parameters.indices.contains(paramIndex) else { return }
            page.parameters[paramIndex].isLocked.toggle()
            liveKit.mfx.setPage(page)
        } else {
            let tIdx = RytmParameter.clamp(trackNumber - 1, min: 0, max: 11)
            guard var page = liveKit.tracks[tIdx].sound.page(for: pageKind), page.parameters.indices.contains(paramIndex) else { return }
            page.parameters[paramIndex].isLocked.toggle()
            liveKit.tracks[tIdx].sound.setPage(page)
        }
        persistActiveKitIfBound()
    }

    func togglePageLock(trackNumber: Int, pageKind: RytmPageKind) {
        if trackNumber == 13 {
            guard var page = liveKit.mfx.page(for: pageKind) else { return }
            page.isLocked.toggle()
            liveKit.mfx.setPage(page)
        } else {
            let tIdx = RytmParameter.clamp(trackNumber - 1, min: 0, max: 11)
            guard var page = liveKit.tracks[tIdx].sound.page(for: pageKind) else { return }
            page.isLocked.toggle()
            liveKit.tracks[tIdx].sound.setPage(page)
        }
        persistActiveKitIfBound()
    }

    func toggleTrackLock(_ trackNumber: Int) {
        let tIdx = RytmParameter.clamp(trackNumber - 1, min: 0, max: 11)
        liveKit.tracks[tIdx].isLocked.toggle()
        persistActiveKitIfBound()
    }

    func rollSelectedFlavor() {
        pushUndoSnapshot()
        liveKit = GeneratorEngine.applyFlavor(
            selectedFlavor,
            to: liveKit,
            limitFilterResonance: limitFilterResonance,
            changeMachines: flavorChangesMachines
        )
        persistActiveKitIfBound()
        statusMessage = "Rolled \(selectedFlavor.rawValue) Flavor across unlocked voices"
    }

    // MARK: - Snapshots & Morphing

    func captureSnapshot(slot: Int) {
        guard liveBank.slots.indices.contains(slot) else { return }
        var copy = liveKit
        copy.name = "\(liveKit.name) [S\(slot + 1)]"
        liveBank.slots[slot] = copy
        statusMessage = "Saved Snapshot S\(slot + 1)"
    }

    func recallSnapshot(slot: Int) {
        guard liveBank.slots.indices.contains(slot), let stored = liveBank.slots[slot] else { return }
        pushUndoSnapshot()
        liveKit = GeneratorEngine.morph(from: stored, to: stored, amount: 0, base: liveKit)
        persistActiveKitIfBound()
        statusMessage = "Recalled Snapshot S\(slot + 1)"
    }

    func scrubMorph(to position: Double) {
        morphPosition = min(max(position, 0), 1)
        guard let kitA = liveBank.slots[liveBank.slotA],
              let kitB = liveBank.slots[liveBank.slotB] else { return }
        liveKit = GeneratorEngine.morph(from: kitA, to: kitB, amount: morphPosition, base: liveKit)
    }

    // MARK: - Pattern, Euclidean, Grooves & Humanize

    func toggleStep(_ stepIndex: Int, trackNumber: Int) {
        let tIdx = RytmParameter.clamp(trackNumber - 1, min: 0, max: 11)
        guard livePattern.tracks[tIdx].steps.indices.contains(stepIndex) else { return }
        livePattern.tracks[tIdx].steps[stepIndex].isEnabled.toggle()
        selectedStepIndex = stepIndex
    }

    func applyEuclideanToSelectedTrack() {
        pushUndoSnapshot()
        let tIdx = RytmParameter.clamp(selectedTrackNumber - 1, min: 0, max: 11)
        livePattern.tracks[tIdx].euclideanEnabled = true
        livePattern.tracks[tIdx] = GeneratorEngine.applyEuclidean(to: livePattern.tracks[tIdx])
        statusMessage = "Applied Euclidean (\(livePattern.tracks[tIdx].euclideanPulses)/\(livePattern.tracks[tIdx].euclideanSteps)) to T\(selectedTrackNumber)"
    }

    func applySelectedGroove() {
        pushUndoSnapshot()
        livePattern = GeneratorEngine.applyGroove(selectedGroove, to: livePattern)
        statusMessage = "Generated \(selectedGroove.displayName) pattern"
    }

    func humanizePattern() {
        pushUndoSnapshot()
        livePattern = GeneratorEngine.applyDillaHumanize(to: livePattern)
        statusMessage = "Applied Dilla Humanize microtiming & velocity feel"
    }

    // MARK: - Scenes, Performances & XY

    func randomizeScenes() {
        pushUndoSnapshot()
        liveKit = GeneratorEngine.randomizeScenes(in: liveKit)
        persistActiveKitIfBound()
        statusMessage = "Randomized unlocked Scene pads"
    }

    func randomizePerformances() {
        pushUndoSnapshot()
        liveKit = GeneratorEngine.randomizePerformances(in: liveKit)
        persistActiveKitIfBound()
        statusMessage = "Randomized unlocked Performance macros"
    }

    func commitPerformancesToKit() {
        pushUndoSnapshot()
        liveKit = GeneratorEngine.commitPerformances(in: liveKit)
        persistActiveKitIfBound()
        statusMessage = "Committed live Performance offsets into base Kit"
    }

    func applyXY1(x: Double, y: Double) {
        // XY 1 controls Master Filter Sweep (Selected Track or All Tracks Cutoff + Resonance)
        let cutoff = Int((x * 127).rounded())
        let resCap = limitFilterResonance ? 74.0 : 112.0
        let res = Int((y * resCap).rounded())
        updateParameter(trackNumber: selectedTrackNumber, pageKind: .filter, paramIndex: 4, newValue: cutoff)
        updateParameter(trackNumber: selectedTrackNumber, pageKind: .filter, paramIndex: 5, newValue: res)
    }

    func applyXY2(x: Double, y: Double) {
        // XY 2 controls Master FX Delay Feedback & Distortion Amount
        let fdb = Int((x * 112).rounded())
        let dist = Int((y * 96).rounded())
        updateParameter(trackNumber: 13, pageKind: .delay, paramIndex: 3, newValue: fdb)
        updateParameter(trackNumber: 13, pageKind: .distortion, paramIndex: 0, newValue: dist)
    }

    // MARK: - CoreMIDI Streaming & SysEx Sync

    func refreshMIDIPorts() {
        Task {
            await RytmMIDIService.shared.start { [weak self] sysex in
                Task { @MainActor in
                    self?.handleReceivedSysEx(sysex)
                }
            }
            let outs = await RytmMIDIService.shared.availableOutputs()
            let ins = await RytmMIDIService.shared.availableInputs()
            self.midiOutputs = outs
            self.midiInputs = ins
            if midiProfile.selectedOutputID == nil,
               let rytmOut = outs.first(where: { $0.name.localizedCaseInsensitiveContains("rytm") || $0.name.localizedCaseInsensitiveContains("elektron") }) {
                midiProfile.selectedOutputID = rytmOut.id
            }
            if midiProfile.selectedInputID == nil,
               let rytmIn = ins.first(where: { $0.name.localizedCaseInsensitiveContains("rytm") || $0.name.localizedCaseInsensitiveContains("elektron") }) {
                midiProfile.selectedInputID = rytmIn.id
                await RytmMIDIService.shared.connectInput(uniqueID: rytmIn.id)
            }
        }
    }

    private func sendParameterMIDI(page: RytmPageKind, paramIndex: Int, param: RytmParameter, trackNumber: Int) {
        let bytes = RytmMIDICodec.parameterMessages(
            page: page,
            parameterIndex: paramIndex,
            rawValue: param.value,
            minValue: param.minValue,
            trackNumber: trackNumber,
            profile: midiProfile
        )
        let dest = midiProfile.selectedOutputID
        let key = "\(trackNumber):\(page.rawValue):\(paramIndex)"
        Task {
            await RytmMIDIService.shared.sendBytes(bytes, dedupeKey: key, to: dest)
        }
    }

    func triggerTrackPad(_ trackNumber: Int, velocity: UInt8 = 108) {
        selectedTrackNumber = trackNumber
        let targets: [Int]
        if padMode == .link && linkedTrackNumbers.contains(trackNumber) {
            targets = Array(linkedTrackNumbers).sorted()
        } else {
            targets = [trackNumber]
        }
        let profile = midiProfile
        let dest = profile.selectedOutputID
        Task {
            for t in targets {
                let ch = profile.channel(forTrack: t)
                // Analog Rytm trigger notes: MIDI notes 0..11 trigger Tracks 1..12 chromatically-safe, or note 60 (C4) on track channel
                await RytmMIDIService.shared.sendBytes(RytmMIDICodec.noteOnBytes(channel: ch, note: 60, velocity: velocity), to: dest)
            }
            try? await Task.sleep(for: .milliseconds(90))
            for t in targets {
                let ch = profile.channel(forTrack: t)
                await RytmMIDIService.shared.sendBytes(RytmMIDICodec.noteOffBytes(channel: ch, note: 60), to: dest)
            }
        }
    }

    func triggerChromaticNote(semitoneOffset: Int, velocity: UInt8 = 104) {
        let ch = midiProfile.channel(forTrack: selectedTrackNumber)
        let note = UInt8(RytmParameter.clamp(36 + chromaticOctave * 12 + semitoneOffset, min: 12, max: 60))
        let dest = midiProfile.selectedOutputID
        Task {
            await RytmMIDIService.shared.sendBytes(RytmMIDICodec.noteOnBytes(channel: ch, note: note, velocity: velocity), to: dest)
            try? await Task.sleep(for: .milliseconds(120))
            await RytmMIDIService.shared.sendBytes(RytmMIDICodec.noteOffBytes(channel: ch, note: note), to: dest)
        }
    }

    func pushKitToRytmWorkbuffer() {
        guard let dest = midiProfile.selectedOutputID else {
            statusMessage = "Select an Analog Rytm MIDI Out port in Settings (⌘,) before pushing SysEx"
            return
        }
        guard let sysex = try? RytmMIDICodec.exportKitSysEx(liveKit, slot: 0, workbuffer: true) else { return }
        isSysExBusy = true
        statusMessage = "Pushing \(liveKit.name) to Rytm live workbuffer…"
        let pacing = midiProfile.sysexPacingMs
        Task {
            let ok = await RytmMIDIService.shared.sendSysEx(sysex, to: dest, pacingMs: pacing)
            self.isSysExBusy = false
            self.statusMessage = ok ? "Pushed \(liveKit.name) to Rytm (0x80 Workbuffer)" : "SysEx transfer failed — check MIDI port"
        }
    }

    func requestKitFromRytmWorkbuffer() {
        guard let dest = midiProfile.selectedOutputID else {
            statusMessage = "Select an Analog Rytm MIDI In/Out port in Settings (⌘,) first"
            return
        }
        let req = RytmMIDICodec.requestDumpMessage(kind: .kitRequest, slot: 0, workbuffer: true)
        statusMessage = "Requested live Kit dump from Rytm…"
        Task {
            _ = await RytmMIDIService.shared.sendSysEx(req, to: dest, pacingMs: midiProfile.sysexPacingMs)
        }
    }

    private func handleReceivedSysEx(_ data: Data) {
        if let kit = RytmMIDICodec.importKitSysEx(data) {
            pushUndoSnapshot()
            liveKit = kit
            statusMessage = "Received Kit '\(kit.name)' via SysEx"
        } else {
            statusMessage = "Received Elektron SysEx frame (\(data.count) bytes)"
        }
    }
}
