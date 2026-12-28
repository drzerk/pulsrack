import AppKit
import Foundation
import SwiftData
import SwiftUI
import PulsrackKit

@Model
final class KitDocument {
    var uuid: UUID = UUID()
    var title: String
    var summary: String = ""
    var payloadJSON: Data = Data()
    var isFavorite: Bool = false
    var rating: Int = 0
    var tags: String = ""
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
        get { (try? JSONDecoder().decode(RytmKit.self, from: payloadJSON))?.current ?? RytmKit(id: uuid, name: title) }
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
        get { (try? JSONDecoder().decode(RytmSnapshotBank.self, from: payloadJSON))?.current ?? RytmSnapshotBank(id: uuid, name: title) }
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
    var isFavorite: Bool = false
    var rating: Int = 0
    var tags: String = ""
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
        get { (try? JSONDecoder().decode(RytmPattern.self, from: payloadJSON)) ?? RytmPattern(id: uuid, name: title, bpm: bpm) }
        set {
            title = newValue.name
            bpm = newValue.bpm
            payloadJSON = (try? JSONEncoder().encode(newValue)) ?? Data()
        }
    }
}

@Model
final class ProjectDocument {
    var uuid: UUID = UUID()
    var title: String
    var slotCount: Int = 0
    var payloadJSON: Data = Data()
    var updatedAt: Date = Date.now

    init(project: ElektronProject) {
        self.uuid = project.id
        self.title = project.name
        self.slotCount = project.populatedSlotCount
        self.payloadJSON = (try? JSONEncoder().encode(project)) ?? Data()
        self.updatedAt = Date.now
    }

    var decodedProject: ElektronProject {
        get { (try? JSONDecoder().decode(ElektronProject.self, from: payloadJSON)) ?? ElektronProject(id: uuid, name: title) }
        set {
            title = newValue.name
            slotCount = newValue.populatedSlotCount
            payloadJSON = (try? JSONEncoder().encode(newValue)) ?? Data()
            updatedAt = Date.now
        }
    }
}

/// One sound of the Sound Pool library.
@Model
final class SoundDocument {
    var uuid: UUID = UUID()
    var title: String
    var machineID: Int = 0
    var origin: String = ""
    var fingerprint: String = ""
    var isFavorite: Bool = false
    var rating: Int = 0
    var tags: String = ""
    var payloadJSON: Data = Data()
    var createdAt: Date = Date.now

    init(sound: PoolSound) {
        self.uuid = sound.id
        self.title = sound.name
        self.machineID = sound.machine.rawValue
        self.origin = sound.origin
        self.fingerprint = sound.fingerprint
        self.payloadJSON = (try? JSONEncoder().encode(sound)) ?? Data()
        self.createdAt = Date.now
    }

    var machine: RytmMachine { RytmMachine(rawValue: machineID) ?? .disable }
    var sound: PoolSound? { try? JSONDecoder().decode(PoolSound.self, from: payloadJSON) }
}

/// An earlier state of a Kit or Pattern.
@Model
final class VersionDocument {
    var uuid: UUID = UUID()
    var subjectID: UUID = UUID()
    var isPattern: Bool = false
    var title: String = ""
    var reason: String = ""
    var payloadJSON: Data = Data()
    var createdAt: Date = Date.now

    init(subjectID: UUID, isPattern: Bool, title: String, reason: String, payload: Data) {
        self.subjectID = subjectID
        self.isPattern = isPattern
        self.title = title
        self.reason = reason
        self.payloadJSON = payload
    }

    var kit: RytmKit? { isPattern ? nil : try? JSONDecoder().decode(RytmKit.self, from: payloadJSON) }
    var pattern: RytmPattern? { isPattern ? try? JSONDecoder().decode(RytmPattern.self, from: payloadJSON) : nil }
}

/// A live set: what to play, in order.
@Model
final class SetlistDocument {
    var uuid: UUID = UUID()
    var title: String = "Setlist"
    var payloadJSON: Data = Data()
    var createdAt: Date = Date.now

    init(title: String, entries: [SetEntry] = []) {
        self.title = title
        self.payloadJSON = (try? JSONEncoder().encode(entries)) ?? Data()
    }

    var entries: [SetEntry] {
        get { (try? JSONDecoder().decode([SetEntry].self, from: payloadJSON)) ?? [] }
        set { payloadJSON = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
}

/// One song of a set. It keeps its own copy of the Kit and Pattern, so later edits elsewhere cannot break a show.
struct SetEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    /// What the Analog Four plays and sounds like, and how long the part lasts. Optional: sets saved before have none.
    var a4Kit: A4Kit?
    var a4Pattern: A4Pattern?
    var bars: Int?
    var title: String
    var note: String = ""
    var kit: RytmKit
    var pattern: RytmPattern
}

/// The full-bleed pages: (6 iconic Pulsrack pages + Cross-Project Librarian).
/// Snapshot mode automatically captures every page in Light and Dark mode.
enum SidebarItem: String, CaseIterable, Identifiable {
    case kit
    case mixer
    case chromatic
    case pattern
    case scenes
    case live
    case projects
    case sounds
    case record
    case studio
    case setlist
    case library
    case history

    var id: String { rawValue }

    var title: String {
        switch self {
        case .kit: "Kit"
        case .mixer: "Mixer"
        case .chromatic: "Chromatisch"
        case .pattern: "Pattern"
        case .scenes: "Scenes"
        case .live: "Live"
        case .projects: "Projekte"
        case .sounds: "Sound-Pool"
        case .record: "Aufnahme"
        case .studio: "Plugins"
        case .setlist: "Setlist"
        case .library: "Bibliothek"
        case .history: "Verlauf"
        }
    }

    var symbol: String {
        switch self {
        case .kit: "dial.medium"
        case .mixer: "slider.vertical.3"
        case .chromatic: "pianokeys"
        case .pattern: "square.grid.4x3.fill"
        case .scenes: "wand.and.stars"
        case .live: "bolt.horizontal.fill"
        case .projects: "folder"
        case .sounds: "waveform"
        case .record: "record.circle"
        case .studio: "puzzlepiece.extension"
        case .setlist: "list.number"
        case .library: "books.vertical"
        case .history: "clock.arrow.circlepath"
        }
    }

    var shortcutKey: KeyEquivalent {
        switch self {
        case .kit: "1"
        case .mixer: "2"
        case .chromatic: "3"
        case .pattern: "4"
        case .scenes: "5"
        case .live: "6"
        case .projects: "7"
        case .sounds: "8"
        case .record: "9"
        case .studio: "u"
        case .setlist: "b"
        case .library: "0"
        case .history: "y"
        }
    }
}

enum KitBottomSubTab: String, CaseIterable, Identifiable {
    case trk = "TRK"
    case mfx = "MFX"
    case mod = "MOD"
    case stn = "STN"
    var id: String { rawValue }
}

enum HardwarePadMode: String, CaseIterable, Identifiable {
    case track = "Track"
    case initMode = "Init"
    case solo = "Solo"
    case mute = "Mute"
    case engine = "Eng"
    case lock = "Lock"
    case link = "Link"
    var id: String { rawValue }
}

struct SelectedParamFocus: Equatable {
    var trackNumber: Int
    var pageKind: RytmPageKind
    var paramIndex: Int
}

enum PatternDetail { case none, trig, pLocks }

@Observable
final class AppModel {
    let container: ModelContainer
    var sidebar: SidebarItem? = .kit
    var kitSubTab: KitBottomSubTab = .trk
    var showAICoPilot: Bool = false
    var selectedKitDocID: PersistentIdentifier?

    // Unified Live-Act Rig State (Analog Rytm + Analog Four + Musical Context)
    var rigMode: RigMode = .rytm
    var musicalRoot: MusicalRoot = .f
    var musicalScale: MusicalScale = .minor
    var filterFollowsNote: Bool = true
    var songMacroValue: Double = 0.35

    // Analog Rytm Live Buffers
    var liveKit: RytmKit = RytmKit(name: "Init Kit")
    var livePattern: RytmPattern = GeneratorEngine.applyGroove(.techno, to: RytmPattern(name: "Pattern A01"), seed: 1) {
        didSet { if oldValue.bpm != livePattern.bpm { transportChanged() } }
    }
    var liveBank: RytmSnapshotBank = RytmSnapshotBank(name: "Session Snapshots")
    var patternSnapshots: [RytmPattern?] = Array(repeating: nil, count: 12)
    var morphPosition: Double = 0.0

    // Analog Four Live Buffers
    var liveA4Kit: A4Kit = A4Generator.applyFlavor(.dubChord, to: A4Kit(name: "A4 Dub Chords"), root: .f, seed: 21)
    var liveA4Pattern: A4Pattern = A4Pattern(name: "A4 Pattern A01", bpm: 132.0) {
        didSet { if playsFour, oldValue != liveA4Pattern { transportChanged() } }
    }
    var selectedA4TrackNumber: Int = 1 // 1..6
    var selectedA4Flavor: A4Flavor = .dubChord
    var a4Section: A4Section = .osc1
    var a4Panel: A4Panel = .parameters
    var a4PadMode: A4PadMode = .track
    var a4AllTracks: Bool = false
    var a4LockBars: Bool = false
    var a4ModSource: A4ModSource = .velocity
    var a4Clipboard: A4VoiceTrack?
    var a4Snapshots: [A4Kit?] = Array(repeating: nil, count: 12)
    var a4SnapshotSlot: Int = 0
    var a4Morph: Double = 0
    var a4Octave: Int = 3
    var a4Velocity: Int = 100
    var a4Latch: Bool = false
    var a4KeyControl: A4KeyControl = .filter1

    // Cross-Project Librarian (Project A <-> Project B)
    var projectA: ElektronProject = ElektronProject(name: "Club Set Alpha", masterBPM: 132.0, musicalRoot: .f, musicalScale: .minor)
    var projectB: ElektronProject = ElektronProject(name: "Warehouse Crate B", masterBPM: 136.0, musicalRoot: .c, musicalScale: .phrygian)
    var selectedSlotA: Int = 0 // 0..127 (A01..H16)
    var selectedSlotB: Int = 0
    var activeBankA: Int = 0 // 0..7 (A..H)
    var activeBankB: Int = 0

    var showAutoMix = false
    var showSetupAssistant = false
    var showHelp = false

    // Library, history and setlist pages
    var librarySearch = ""
    var libraryKind: LibraryKind? = nil
    var libraryFavoritesOnly = false
    var libraryMinRating = 0
    var librarySelection: PersistentIdentifier?
    var historySelection: PersistentIdentifier?
    var historyAllSubjects = false
    var activeSetlistID: PersistentIdentifier?
    var setEntrySelection: UUID?
    var isPerforming = false
    /// What the last automatic version looked like, so unchanged work is not kept twice.
    @ObservationIgnored var autosave: Task<Void, Never>?

    /// Audio Units and MIDI clips per drum track.
    let rack = PluginRack()

    /// Audio and MIDI recording.
    let recorder = Recorder()

    // Sound Pool
    var selectedSoundID: PersistentIdentifier?
    var soundSearch: String = ""
    var soundsFitTrackOnly: Bool = false
    /// A running read of the Rytm's whole pool, so it can be stopped.
    @ObservationIgnored var poolRead: Task<Void, Never>?
    var isReadingPool: Bool = false

    // Selection & Generative Options
    var activeHardwarePage: RytmPageKind = .synth
    var hardwarePadMode: HardwarePadMode = .track
    var activeSequencerBar: Int = 0
    var fineDials: Bool = false
    var levelsLocked: Bool = false
    var liveMuteMode: Bool = false
    var activeKitBank: Int = 0 // 0..7 (A..H)
    var lockDialsOnClick: Bool = false
    var patternEditAllTracks: Bool = false
    var patternStepsShown: Int = 32 // 16, 32 or 64
    var patternDetail: PatternDetail = .none
    var patternBankView: Int = 0 // 0..7 (A..H)
    var patternSnapshotBank: Int = 0
    var selectedTrackNumber: Int = 1
    var selectedStepIndex: Int = 0
    var selectedScenePadIndex: Int = 0
    var selectedSceneEntry: UUID?
    var selectedPerfEntry: UUID?
    var macroClipboard: [RytmMacroEntry] = []
    var selectedPerfPadIndex: Int = 0
    var selectedParam: SelectedParamFocus? = SelectedParamFocus(trackNumber: 1, pageKind: .synth, paramIndex: 0)
    var allTracksLink: Bool = false
    var selectedFlavor: KitFlavor = .subs
    var flavorChangesMachines: Bool = true
    var limitFilterResonance: Bool = true
    var selectedGroove: GroovePreset = .techno

    // Chromatic & Triple XY Pads (Filter · Drive · FX)
    var linkedTrackNumbers: Set<Int> = [1, 5]
    var chromaticOctave: Int = 0
    var xyFilterX: Double = 0.78
    var xyFilterY: Double = 0.22
    var xyDriveX: Double = 0.28
    var xyDriveY: Double = 0.34
    var xyFXX: Double = 0.32
    var xyFXY: Double = 0.40

    // MIDI & Status
    @ObservationIgnored private var incomingMIDI = RytmMIDIInput()
    var midiProfile: RytmMIDIProfile = RytmMIDIProfile() {
        didSet {
            if oldValue.selectedOutputID != midiProfile.selectedOutputID { transportChanged() }
            // What the Rytm sends by itself only arrives once its input is connected.
            guard oldValue.selectedInputID != midiProfile.selectedInputID, !Store.isOverridden else { return }
            let input = midiProfile.selectedInputID
            Task { await RytmMIDIService.shared.connectInput(uniqueID: input) }
        }
    }
    var a4MIDIOutputID: Int32? {
        didSet { if oldValue != a4MIDIOutputID { transportChanged() } }
    }
    /// While on, only questions go to the devices. The MIDI service enforces it.
    var midiReadOnly: Bool = AppModel.storedReadOnly {
        didSet { if oldValue != midiReadOnly { readOnlyChanged() } }
    }
    /// Nil until the devices were searched for.
    var discoveredDevices: [DiscoveredDevice]?
    var isDiscovering = false

    // Transport
    @ObservationIgnored let transport = MIDITransport()
    @ObservationIgnored var transportQueue: Task<Void, Never>?
    @ObservationIgnored var clockWatch: Task<Void, Never>?
    @ObservationIgnored var takeStartedPlayback = false
    var transportState = MIDITransport.State()
    var otherClockHeard = false
    /// The pattern last asked for over program change; the devices do not report theirs.
    var patternSlot: Int?
    var clockMaster: Bool = AppModel.stored(AppModel.clockMasterKey, or: false) {
        didSet { Self.remember(clockMaster, Self.clockMasterKey); transportChanged() }
    }
    var rytmProgramChannel: UInt8 = UInt8(AppModel.stored(AppModel.rytmProgramKey, or: 13)) {
        didSet { Self.remember(Int(rytmProgramChannel), Self.rytmProgramKey) }
    }
    /// Pulsrack plays the Four's notes along with its clock.
    var playsFour: Bool = AppModel.stored(AppModel.playsFourKey, or: false) {
        didSet { Self.remember(playsFour, Self.playsFourKey); transportChanged() }
    }
    /// The bar since Start, while Pulsrack counts, and the bar at which the shown set entry began.
    var songBar: Int?
    var entryBar = 0
    var entryShownAt = Date.now
    @ObservationIgnored var barWatch: Task<Void, Never>?
    var a4ProgramChannel: UInt8 = UInt8(AppModel.stored(AppModel.a4ProgramKey, or: 13)) {
        didSet { Self.remember(Int(a4ProgramChannel), Self.a4ProgramKey) }
    }
    var midiOutputs: [MIDIEndpointDescriptor] = []
    var midiInputs: [MIDIEndpointDescriptor] = []
    var statusMessage: String = "Rytm + Analog Four Live-Studio bereit"
    var isSysExBusy: Bool = false
    /// Set when the Rytm changed since Pulsrack last saw it; a send then waits for a yes.
    var overwriteQuestion: ElektronSysEx.Object?
    /// Shown when a send had to be taken back.
    var sendAlert: String?
    /// How SysEx leaves the app. The self-test puts a stand-in Rytm here.
    @ObservationIgnored var standIn: (@MainActor (Data) async -> Bool)?
    /// Where the content the last send replaced was saved.
    @ObservationIgnored var keptNote = ""
    /// What was sent to the Rytm, newest first.
    var sendRecords: [SendRecord] = []
    /// The Sound and track a "geändert" question is about.
    @ObservationIgnored var soundQuestion: (sound: PoolSound, track: Int)?
    /// A dump Pulsrack asked for and is waiting on.
    @ObservationIgnored var pendingDump: PendingDump?
    /// Requests that ran out of time, whose answers may still arrive.
    @ObservationIgnored var lateAnswers: [LateAnswer] = []
    /// The last kit dump seen. Exporting a .syx writes the live Kit over it.
    @ObservationIgnored var deviceKit: ElektronSysEx.Dump?
    var canUndo: Bool = false
    var canRedo: Bool = false

    var settingsTab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settings.tab") ?? "") ?? .general {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(settingsTab.rawValue, forKey: "settings.tab") } }
    }

    /// What undo brings back, including which library Kit was open: restoring one Kit
    /// while another stays open would save it over that one.
    private struct Moment {
        var kit: RytmKit
        var pattern: RytmPattern
        var a4Kit: A4Kit
        var a4Pattern: A4Pattern
        var openKit: PersistentIdentifier?
    }

    @ObservationIgnored private var undoHistory: [Moment] = []
    @ObservationIgnored private var redoHistory: [Moment] = []

    init(container: ModelContainer) {
        self.container = container
        var slot0 = liveKit
        slot0.name = "K1 Anchor"
        let slot1 = GeneratorEngine.applyFlavor(.dirty, to: liveKit, limitFilterResonance: true, seed: 108)
        liveBank.slots[0] = slot0
        liveBank.slots[1] = slot1
        patternSnapshots[0] = livePattern
        seedInitialProjects()
    }

    private func seedInitialProjects() {
        projectA.rytmKits = [liveKit, GeneratorEngine.applyFlavor(.subs, to: RytmKit(name: "Sub Bunker"), seed: 11)]
        projectA.a4Kits = [liveA4Kit, A4Generator.applyFlavor(.acid303, to: A4Kit(name: "303 Razor"), root: .f, seed: 12)]
        for i in 0..<8 {
            let pat = GeneratorEngine.applyGroove(GroovePreset.allCases[i % GroovePreset.allCases.count], to: RytmPattern(name: "Set A\(i + 1)"), seed: UInt64(i + 1))
            let a4Pat = A4Pattern(name: "A4 A\(i + 1)", bpm: pat.bpm)
            projectA.slots[i] = ProjectSlotItem(
                slotIndex: i,
                rytmPattern: pat,
                rytmKitID: projectA.rytmKits[i % projectA.rytmKits.count].id,
                a4Pattern: a4Pat,
                a4KitID: projectA.a4Kits[i % projectA.a4Kits.count].id
            )
        }

        projectB.rytmKits = [GeneratorEngine.applyFlavor(.dirty, to: RytmKit(name: "Industrial Kit"), seed: 33)]
        projectB.a4Kits = [A4Generator.applyFlavor(.berlinLead, to: A4Kit(name: "Warehouse Lead"), root: .c, seed: 44)]
        for i in 0..<4 {
            let pat = GeneratorEngine.applyGroove(.electro, to: RytmPattern(name: "Crate A\(i + 1)"), seed: UInt64(50 + i))
            projectB.slots[i] = ProjectSlotItem(
                slotIndex: i,
                rytmPattern: pat,
                rytmKitID: projectB.rytmKits[0].id,
                a4Pattern: A4Pattern(name: "Crate Synth \(i + 1)", bpm: 136),
                a4KitID: projectB.a4Kits[0].id
            )
        }
    }

    var selectedTrack: RytmTrack {
        get { liveKit.tracks[RytmParameter.clamp(selectedTrackNumber - 1, min: 0, max: 11)] }
        set { liveKit.tracks[RytmParameter.clamp(selectedTrackNumber - 1, min: 0, max: 11)] = newValue }
    }

    var selectedSequence: RytmTrackSequence {
        get { livePattern.tracks[RytmParameter.clamp(selectedTrackNumber - 1, min: 0, max: 11)] }
        set { livePattern.tracks[RytmParameter.clamp(selectedTrackNumber - 1, min: 0, max: 11)] = newValue }
    }

    var selectedA4Track: A4VoiceTrack {
        get { liveA4Kit.tracks[RytmParameter.clamp(selectedA4TrackNumber - 1, min: 0, max: 5)] }
        set { liveA4Kit.tracks[RytmParameter.clamp(selectedA4TrackNumber - 1, min: 0, max: 5)] = newValue }
    }

    // MARK: - Undo / Redo

    private var moment: Moment {
        Moment(kit: liveKit, pattern: livePattern, a4Kit: liveA4Kit, a4Pattern: liveA4Pattern, openKit: selectedKitDocID)
    }

    func pushUndoSnapshot() {
        undoHistory.append(moment)
        if undoHistory.count > 40 { undoHistory.removeFirst() }
        redoHistory.removeAll()
        canUndo = !undoHistory.isEmpty
        canRedo = false
    }

    func undo() {
        guard let prev = undoHistory.popLast() else { return }
        redoHistory.append(moment)
        apply(prev)
        statusMessage = "Widerrufen"
    }

    func redo() {
        guard let next = redoHistory.popLast() else { return }
        undoHistory.append(moment)
        apply(next)
        statusMessage = "Wiederholt"
    }

    private func apply(_ moment: Moment) {
        sendLevels(from: liveKit, to: moment.kit)
        liveKit = moment.kit
        livePattern = moment.pattern
        sendA4(from: liveA4Kit, to: moment.a4Kit)
        liveA4Kit = moment.a4Kit
        liveA4Pattern = moment.a4Pattern
        let documents = (try? container.mainContext.fetch(FetchDescriptor<KitDocument>())) ?? []
        selectedKitDocID = documents.first { $0.persistentModelID == moment.openKit }?.persistentModelID
        persistActiveKitIfBound()
        canUndo = !undoHistory.isEmpty
        canRedo = !redoHistory.isEmpty
    }

    /// Track levels are sent as they move, so taking a change back has to send them too.
    private func sendLevels(from old: RytmKit, to new: RytmKit) {
        guard old.id == new.id, let destination = midiProfile.selectedOutputID else { return }
        var bytes: [UInt8] = []
        for (before, after) in zip(old.tracks, new.tracks) where before.level != after.level {
            bytes += RytmMIDICodec.ccBytes(channel: midiProfile.channel(forTrack: after.trackNumber), controller: 95,
                                           value: UInt8(RytmParameter.clamp(after.level, min: 0, max: 127)))
        }
        guard !bytes.isEmpty else { return }
        Task { await RytmMIDIService.shared.sendBytes(bytes, to: destination) }
    }

    // MARK: - Library & Archive Bootstrap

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

        if let archivePath = ProcessInfo.processInfo.environment["PULSRACK_SEED_ARCHIVE"],
           !archivePath.isEmpty,
           FileManager.default.isReadableFile(atPath: archivePath),
           let imported = try? ColliderArchiveImporter.importFromURL(URL(fileURLWithPath: archivePath)),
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

    func createNewKit(name: String = "Neues Kit") {
        pushUndoSnapshot()
        let kit = RytmKit(name: name)
        let doc = KitDocument(kit: kit)
        container.mainContext.insert(doc)
        try? container.mainContext.save()
        selectedKitDocID = doc.id
        liveKit = kit
        if !projectA.rytmKits.contains(where: { $0.id == kit.id }) {
            projectA.rytmKits.append(kit)
        }
        statusMessage = "\(kit.name) angelegt"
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
        projectA.rytmKits.append(copy)
        statusMessage = "\(copy.name) dupliziert"
    }

    func loadKitDocument(_ doc: KitDocument) {
        if selectedKitDocID != doc.id { keepVersion(kit: liveKit, reason: "Vor dem Laden eines anderen Kits") }
        selectedKitDocID = doc.id
        liveKit = doc.decodedKit
        statusMessage = "Kit geladen: \(liveKit.name)"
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
            if !projectA.rytmKits.contains(where: { $0.name == kit.name }) {
                projectA.rytmKits.append(kit)
            }
        }
        for track in result.standaloneTracks {
            projectA.soundPool.append(track)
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

    // MARK: - Rytm & Analog Four Mutations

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
                sendParameterMIDI(page: pageKind, paramIndex: paramIndex, param: otherPage.parameters[paramIndex], trackNumber: otherIdx + 1)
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
        if rigMode == .analogFour {
            liveA4Kit = A4Generator.applyFlavor(selectedA4Flavor, to: liveA4Kit, root: musicalRoot, limitResonance: limitFilterResonance)
            statusMessage = "A4 \(selectedA4Flavor.rawValue) in \(musicalRoot.label) \(musicalScale.rawValue) gewürfelt"
            return
        }
        liveKit = GeneratorEngine.applyFlavor(
            selectedFlavor,
            to: liveKit,
            limitFilterResonance: limitFilterResonance,
            changeMachines: flavorChangesMachines
        )
        if rigMode == .dual {
            liveA4Kit = A4Generator.applyFlavor(selectedA4Flavor, to: liveA4Kit, root: musicalRoot, limitResonance: limitFilterResonance)
        }
        persistActiveKitIfBound()
        statusMessage = "Flavor \(selectedFlavor.rawValue) gewürfelt"
    }

    func rollA4Flavor(_ flavor: A4Flavor? = nil) {
        pushUndoSnapshot()
        if let flavor { selectedA4Flavor = flavor }
        liveA4Kit = A4Generator.applyFlavor(selectedA4Flavor, to: liveA4Kit, root: musicalRoot, limitResonance: limitFilterResonance)
        for t in 0..<4 {
            A4Generator.generateScaleSequence(for: &liveA4Pattern.tracks[t], root: musicalRoot, scale: musicalScale, density: t == 0 ? 6 : 4)
        }
        statusMessage = "A4 \(selectedA4Flavor.rawValue) erzeugt (\(musicalRoot.label) \(musicalScale.rawValue))"
    }

    // MARK: - Snapshots & Morphing

    func captureSnapshot(slot: Int) {
        guard liveBank.slots.indices.contains(slot) else { return }
        var copy = liveKit
        copy.name = "\(liveKit.name) [K\(slot + 1)]"
        liveBank.slots[slot] = copy
        statusMessage = "Snapshot K\(slot + 1) gespeichert"
    }

    func recallSnapshot(slot: Int) {
        guard liveBank.slots.indices.contains(slot), let stored = liveBank.slots[slot] else { return }
        pushUndoSnapshot()
        liveKit = GeneratorEngine.morph(from: stored, to: stored, amount: 0, base: liveKit)
        persistActiveKitIfBound()
        statusMessage = "Snapshot K\(slot + 1) geladen"
    }

    func scrubMorph(to position: Double) {
        morphPosition = min(max(position, 0), 1)
        guard let kitA = liveBank.slots[liveBank.slotA],
              let kitB = liveBank.slots[liveBank.slotB] else { return }
        liveKit = GeneratorEngine.morph(from: kitA, to: kitB, amount: morphPosition, base: liveKit)
    }

    // MARK: - Cross-Project Librarian Actions

    func storeLiveIntoProjectSlot(isProjectA: Bool, slotIndex: Int) {
        pushUndoSnapshot()
        let idx = RytmParameter.clamp(slotIndex, min: 0, max: 127)
        if isProjectA {
            if !projectA.rytmKits.contains(where: { $0.id == liveKit.id }) {
                projectA.rytmKits.append(liveKit)
            }
            if !projectA.a4Kits.contains(where: { $0.id == liveA4Kit.id }) {
                projectA.a4Kits.append(liveA4Kit)
            }
            projectA.slots[idx] = ProjectSlotItem(
                slotIndex: idx,
                rytmPattern: livePattern,
                rytmKitID: liveKit.id,
                a4Pattern: liveA4Pattern,
                a4KitID: liveA4Kit.id
            )
            statusMessage = "Live-Rig gespeichert → \(projectA.name) [\(ProjectSlotItem.slotCode(for: idx))]"
        } else {
            if !projectB.rytmKits.contains(where: { $0.id == liveKit.id }) {
                projectB.rytmKits.append(liveKit)
            }
            if !projectB.a4Kits.contains(where: { $0.id == liveA4Kit.id }) {
                projectB.a4Kits.append(liveA4Kit)
            }
            projectB.slots[idx] = ProjectSlotItem(
                slotIndex: idx,
                rytmPattern: livePattern,
                rytmKitID: liveKit.id,
                a4Pattern: liveA4Pattern,
                a4KitID: liveA4Kit.id
            )
            statusMessage = "Live-Rig gespeichert → \(projectB.name) [\(ProjectSlotItem.slotCode(for: idx))]"
        }
    }

    func loadSlotFromProject(isProjectA: Bool, slotIndex: Int) {
        let proj = isProjectA ? projectA : projectB
        guard proj.slots.indices.contains(slotIndex) else { return }
        let slot = proj.slots[slotIndex]
        guard !slot.isEmpty else {
            statusMessage = "Platz \(slot.code) ist leer"
            return
        }
        pushUndoSnapshot()
        if let rp = slot.rytmPattern { livePattern = rp }
        if let rk = proj.rytmKit(for: slot) { liveKit = rk }
        if let ap = slot.a4Pattern { liveA4Pattern = ap }
        if let ak = proj.a4Kit(for: slot) { liveA4Kit = ak }
        musicalRoot = proj.musicalRoot
        musicalScale = proj.musicalScale
        statusMessage = "\(proj.name) [\(slot.code)] geladen (Rytm + A4)"
    }

    func transferProjectSlotAtoB(move: Bool = false) {
        ProjectOrganizer.transferSlot(
            from: &projectA,
            sourceIndex: selectedSlotA,
            to: &projectB,
            destIndex: selectedSlotB,
            move: move
        )
        statusMessage = "\(move ? "Verschoben" : "Kopiert"): \(ProjectSlotItem.slotCode(for: selectedSlotA)) + verknüpfte Kits → \(projectB.name) [\(ProjectSlotItem.slotCode(for: selectedSlotB))]"
    }

    func transferProjectSlotBtoA(move: Bool = false) {
        ProjectOrganizer.transferSlot(
            from: &projectB,
            sourceIndex: selectedSlotB,
            to: &projectA,
            destIndex: selectedSlotA,
            move: move
        )
        statusMessage = "\(move ? "Verschoben" : "Kopiert"): \(ProjectSlotItem.slotCode(for: selectedSlotB)) + verknüpfte Kits → \(projectA.name) [\(ProjectSlotItem.slotCode(for: selectedSlotA))]"
    }

    // MARK: - Pattern, Euclidean, Grooves & Humanize

    func toggleStep(_ stepIndex: Int, trackNumber: Int) {
        if rigMode == .analogFour {
            let tIdx = RytmParameter.clamp(trackNumber - 1, min: 0, max: 5)
            guard liveA4Pattern.tracks[tIdx].steps.indices.contains(stepIndex) else { return }
            liveA4Pattern.tracks[tIdx].steps[stepIndex].isEnabled.toggle()
            selectedStepIndex = stepIndex
            return
        }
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
        statusMessage = "Euclidean \(livePattern.tracks[tIdx].euclideanPulses)/\(livePattern.tracks[tIdx].euclideanSteps) → T\(selectedTrackNumber)"
    }

    func applySelectedGroove() {
        pushUndoSnapshot()
        livePattern = GeneratorEngine.applyGroove(selectedGroove, to: livePattern)
        liveA4Pattern.bpm = livePattern.bpm
        for t in 0..<4 {
            A4Generator.generateScaleSequence(for: &liveA4Pattern.tracks[t], root: musicalRoot, scale: musicalScale, density: t == 0 ? 6 : 3)
        }
        statusMessage = "\(selectedGroove.displayName) erzeugt (\(Int(livePattern.bpm)) BPM)"
    }

    func humanizePattern() {
        pushUndoSnapshot()
        livePattern = GeneratorEngine.applyDillaHumanize(to: livePattern)
        statusMessage = "Dilla-Humanize angewendet"
    }

    /// The Tracks a Pattern edit works on: the selected one, or all of them with ALL on.
    var patternTargets: [Int] {
        patternEditAllTracks ? Array(livePattern.tracks.indices) : [min(max(selectedTrackNumber - 1, 0), 11)]
    }

    func editPattern(_ edit: TrackEdit, _ name: String) {
        let next = PatternTools.apply(edit, to: livePattern, tracks: patternTargets)
        replacePattern(next, name)
    }

    /// Every Pattern change goes through here, so each one can be undone.
    func replacePattern(_ next: RytmPattern, _ name: String) {
        guard next != livePattern else {
            statusMessage = "\(name): nichts zu ändern (leer oder gesperrt)"
            return
        }
        pushUndoSnapshot()
        livePattern = next
        statusMessage = "\(name) → \(patternEditAllTracks ? "all Tracks" : "T\(selectedTrackNumber)")"
    }

    func moveSelectedTrack(by delta: Int) {
        let from = selectedTrackNumber - 1
        let next = PatternTools.swapTracks(from, from + delta, in: livePattern)
        guard next != livePattern else { return }
        replacePattern(next, "Spur verschieben")
        selectedTrackNumber += delta
    }

    func fillPatternSnapshots() {
        patternSnapshots = PatternTools.variations(of: livePattern)
        statusMessage = "P1–P12 mit Variationen gefüllt"
    }

    /// Project A slots that `storePatternSnapshots` would overwrite.
    func occupiedSlots(inBank bank: Int) -> Int {
        (0..<12).filter { patternSnapshots[$0] != nil && projectA.slots[bank * 16 + $0].rytmPattern != nil }.count
    }

    func storePatternSnapshots(inBank bank: Int) {
        var stored = 0
        for i in 0..<12 {
            guard let pattern = patternSnapshots[i] else { continue }
            let index = bank * 16 + i
            let old = projectA.slots[index]
            projectA.slots[index] = ProjectSlotItem(
                slotIndex: index, rytmPattern: pattern, rytmKitID: old.rytmKitID,
                a4Pattern: old.a4Pattern, a4KitID: old.a4KitID
            )
            stored += 1
        }
        statusMessage = "\(stored) Patterns in Projekt A, Bank \(["A", "B", "C", "D", "E", "F", "G", "H"][bank]) gespeichert"
    }

    /// Loads only the Pattern of a Project A slot. The Kit stays.
    func loadPattern(fromSlot index: Int) {
        guard projectA.slots.indices.contains(index), let pattern = projectA.slots[index].rytmPattern else {
            statusMessage = "Platz \(ProjectSlotItem.slotCode(for: index)) hat kein Pattern"
            return
        }
        selectedSlotA = index
        pushUndoSnapshot()
        livePattern = pattern
        statusMessage = "Pattern \(ProjectSlotItem.slotCode(for: index)) geladen"
    }

    // MARK: - Scenes, Performances & Triple XY Pads

    /// Every Scene and Performance edit goes through here, so each one can be undone.
    func replaceKit(_ next: RytmKit, _ name: String) {
        guard next != liveKit else {
            statusMessage = "\(name): nichts zu ändern (leer oder gesperrt)"
            return
        }
        pushUndoSnapshot()
        liveKit = next
        persistActiveKitIfBound()
        statusMessage = name
    }

    /// Kit-wide tools work on every unlocked Track.
    func runKitTool(_ tool: KitTool, _ name: String) {
        replaceKit(KitTools.apply(tool, to: liveKit, tracks: Array(liveKit.tracks.indices)), name)
    }

    /// Sample, Hybrid and Reset work on the selected Track, or on all of them with All on.
    func runTrackTool(_ tool: KitTool, _ name: String) {
        let targets = allTracksLink ? Array(liveKit.tracks.indices) : [min(max(selectedTrackNumber - 1, 0), 11)]
        replaceKit(KitTools.apply(tool, to: liveKit, tracks: targets), "\(name) → \(allTracksLink ? "all Tracks" : "T\(selectedTrackNumber)")")
    }

    /// Loads only the Kit of a Project A slot. The Pattern stays.
    func loadKit(fromSlot index: Int) {
        guard projectA.slots.indices.contains(index), let kit = projectA.rytmKit(for: projectA.slots[index]) else {
            statusMessage = "Platz \(ProjectSlotItem.slotCode(for: index)) hat kein Kit"
            return
        }
        pushUndoSnapshot()
        liveKit = kit
        statusMessage = "Kit \(kit.name) geladen"
    }

    /// Jumps to another filled slot of Project A.
    func playRandomSlot() {
        let filled = projectA.slots.indices.filter { !projectA.slots[$0].isEmpty && $0 != selectedSlotA }
        guard let next = filled.randomElement() else {
            statusMessage = "Projekt A hat keinen weiteren belegten Platz"
            return
        }
        selectedSlotA = next
        activeBankA = next / 16
        loadSlotFromProject(isProjectA: true, slotIndex: next)
    }

    /// Moves one value on every unlocked Track: level, or a parameter of the Amp page.
    func nudgeLive(_ code: String?, by delta: Int, _ name: String) {
        var next = liveKit
        for i in next.tracks.indices where !next.tracks[i].isLocked {
            if let code {
                guard !next.tracks[i].sound.ampPage.isLocked, var p = next.tracks[i].sound.ampPage[short: code], !p.isLocked else { continue }
                p.setClamped(p.value + delta)
                next.tracks[i].sound.ampPage[short: code] = p
            } else {
                next.tracks[i].level = min(max(next.tracks[i].level + delta, 0), 127)
            }
        }
        replaceKit(next, name)
    }

    func raiseSends(by delta: Int, _ name: String) {
        var next = liveKit
        for i in next.tracks.indices where !next.tracks[i].isLocked && !next.tracks[i].sound.ampPage.isLocked {
            for code in ["DEL", "REV"] {
                guard var p = next.tracks[i].sound.ampPage[short: code], !p.isLocked else { continue }
                p.setClamped(p.value + delta)
                next.tracks[i].sound.ampPage[short: code] = p
            }
        }
        replaceKit(next, name)
    }

    func selectMacroPad(_ side: MacroSide, _ pad: Int) {
        if side == .scenes {
            // A second click on the selected Scene switches it on or off.
            if selectedScenePadIndex == pad { liveKit.activeSceneIndex = liveKit.activeSceneIndex == pad ? nil : pad }
            selectedScenePadIndex = pad
        } else {
            selectedPerfPadIndex = pad
        }
    }

    func selectMacroEntry(_ side: MacroSide, _ pad: Int, _ id: UUID) {
        if side == .scenes {
            selectedScenePadIndex = pad
            selectedSceneEntry = id
        } else {
            selectedPerfPadIndex = pad
            selectedPerfEntry = id
        }
    }

    func toggleMacroPadLock(_ side: MacroSide, _ pad: Int) {
        if side == .scenes { liveKit.scenes[pad].isLocked.toggle() } else { liveKit.performances[pad].isLocked.toggle() }
        persistActiveKitIfBound()
    }

    func toggleMacroEntryLock(_ side: MacroSide, _ pad: Int, _ id: UUID) {
        if side == .scenes, let i = liveKit.scenes[pad].entries.firstIndex(where: { $0.id == id }) {
            liveKit.scenes[pad].entries[i].isLocked.toggle()
        } else if side == .performances, let i = liveKit.performances[pad].entries.firstIndex(where: { $0.id == id }) {
            liveKit.performances[pad].entries[i].isLocked.toggle()
        }
        persistActiveKitIfBound()
    }

    func moveMacroEntry(_ side: MacroSide, _ entry: RytmMacroEntry, from: Int, to: Int) {
        let target = MacroTools.entries(of: side, pad: to, in: liveKit)
        let added = MacroTools.paste(target + [entry], to: side, pad: to, in: liveKit)
        // A locked destination keeps its entries, so the move must not delete the original.
        guard from != to, added != liveKit else { return }
        let next = MacroTools.remove(entry.id, from: side, pad: from, in: added)
        guard next != added else { return }
        replaceKit(next, "Eintrag verschieben")
        if let moved = MacroTools.entries(of: side, pad: to, in: liveKit).last { selectMacroEntry(side, to, moved.id) }
    }

    func randomizeScenes() {
        pushUndoSnapshot()
        liveKit = GeneratorEngine.randomizeScenes(in: liveKit)
        persistActiveKitIfBound()
        statusMessage = "Offene Scenes gewürfelt"
    }

    func randomizePerformances() {
        pushUndoSnapshot()
        liveKit = GeneratorEngine.randomizePerformances(in: liveKit)
        persistActiveKitIfBound()
        statusMessage = "Offene Performances gewürfelt"
    }

    func commitPerformancesToKit() {
        pushUndoSnapshot()
        liveKit = GeneratorEngine.commitPerformances(in: liveKit)
        persistActiveKitIfBound()
        statusMessage = "Performance-Werte ins Kit übernommen"
    }

    func applyXYFilter(x: Double, y: Double) {
        let cutoff = Int((x * 127).rounded())
        let resCap = limitFilterResonance ? 74.0 : 112.0
        let res = Int((y * resCap).rounded())
        if rigMode == .analogFour {
            let track = a4TrackIndex
            changeA4 { $0.tracks[track].set("f1.frq", cutoff); $0.tracks[track].set("f1.res", res) }
        } else {
            updateParameter(trackNumber: selectedTrackNumber, pageKind: .filter, paramIndex: 4, newValue: cutoff)
            updateParameter(trackNumber: selectedTrackNumber, pageKind: .filter, paramIndex: 5, newValue: res)
        }
    }

    func applyXYDrive(x: Double, y: Double) {
        let ovr = Int((x * 110).rounded())
        let dist = Int((y * 96).rounded())
        updateParameter(trackNumber: selectedTrackNumber, pageKind: .amp, paramIndex: 3, newValue: ovr)
        updateParameter(trackNumber: 13, pageKind: .distortion, paramIndex: 0, newValue: dist)
    }

    func applyXYFX(x: Double, y: Double) {
        let del = Int((x * 120).rounded())
        let rev = Int((y * 120).rounded())
        updateParameter(trackNumber: selectedTrackNumber, pageKind: .amp, paramIndex: 4, newValue: del)
        updateParameter(trackNumber: selectedTrackNumber, pageKind: .amp, paramIndex: 5, newValue: rev)
    }

    // MARK: - CoreMIDI & SysEx

    func refreshMIDIPorts() {
        Task {
            await RytmMIDIService.shared.start { [weak self] sysex in
                Task { @MainActor in self?.handleReceivedSysEx(sysex) }
            }
            await RytmMIDIService.shared.setReadOnly(midiReadOnly)
            await RytmMIDIService.shared.listen("rytm") { [weak self] _, bytes in
                Task { @MainActor in self?.handleIncomingMIDI(bytes) }
            }
            recorder.sequencer = { [weak self] in await self?.driveSequencers(forTake: $0) }
            AppDelegate.model = self
            transportChanged()
            let outs = await RytmMIDIService.shared.availableOutputs()
            let ins = await RytmMIDIService.shared.availableInputs()
            self.midiOutputs = outs
            self.midiInputs = ins
            if midiProfile.selectedOutputID == nil,
               let rytmOut = outs.first(where: { $0.name.localizedCaseInsensitiveContains("rytm") }) {
                midiProfile.selectedOutputID = rytmOut.id
            }
            if a4MIDIOutputID == nil,
               let a4Out = outs.first(where: { $0.name.localizedCaseInsensitiveContains("four") || $0.name.localizedCaseInsensitiveContains("keys") }) {
                a4MIDIOutputID = a4Out.id
            }
            if midiProfile.selectedInputID == nil,
               let rytmIn = ins.first(where: { $0.name.localizedCaseInsensitiveContains("rytm") }) {
                midiProfile.selectedInputID = rytmIn.id
            }
            // Also for an input the last session brought back.
            await RytmMIDIService.shared.connectInput(uniqueID: midiProfile.selectedInputID)
        }
    }

    private func handleIncomingMIDI(_ bytes: [UInt8]) {
        guard let event = incomingMIDI.receive(bytes, profile: midiProfile) else { return }
        switch event {
        case .pad(let track):
            selectedTrackNumber = track
        case .parameter(let track, let pageKind, let slot, let rawValue):
            let index = track - 1
            guard liveKit.tracks.indices.contains(index),
                  var page = liveKit.tracks[index].sound.page(for: pageKind) else { return }
            let paramIndex = pageKind == .synth
                ? liveKit.tracks[index].machine.synthParameters.firstIndex(where: { $0.slot == slot })
                : slot
            guard let paramIndex, page.parameters.indices.contains(paramIndex) else { return }
            page.parameters[paramIndex].setClamped(page.parameters[paramIndex].shown(fromRaw: rawValue))
            liveKit.tracks[index].sound.setPage(page)
            selectedTrackNumber = track
            activeHardwarePage = pageKind
            kitSubTab = .trk
            selectedParam = SelectedParamFocus(trackNumber: track, pageKind: pageKind, paramIndex: paramIndex)
            statusMessage = "Rytm bearbeitet T\(track) · \(page.parameters[paramIndex].shortName): \(page.parameters[paramIndex].value)"
            persistActiveKitIfBound()
        }
    }

    private func sendParameterMIDI(page: RytmPageKind, paramIndex: Int, param: RytmParameter, trackNumber: Int) {
        let bytes = RytmMIDICodec.parameterMessages(
            page: page,
            parameterIndex: paramIndex,
            rawValue: param.value,
            minValue: param.minValue,
            trackNumber: trackNumber,
            profile: midiProfile,
            synthSlot: liveKit.tracks.indices.contains(trackNumber - 1)
                ? liveKit.tracks[trackNumber - 1].machine.synthParameters.first { $0.shortName == param.shortName }?.slot : nil
        )
        let dest = midiProfile.selectedOutputID
        let key = "\(trackNumber):\(page.rawValue):\(paramIndex)"
        Task { await RytmMIDIService.shared.sendBytes(bytes, dedupeKey: key, to: dest) }
    }

    func triggerTrackPad(_ trackNumber: Int, velocity: UInt8 = 108) {
        selectedTrackNumber = trackNumber
        let targets = linkedTrackNumbers.contains(trackNumber) && hardwarePadMode == .link
            ? Array(linkedTrackNumbers).sorted()
            : [trackNumber]
        let profile = midiProfile
        let dest = profile.selectedOutputID
        Task {
            for t in targets {
                let ch = profile.channel(forTrack: t)
                await RytmMIDIService.shared.sendBytes(RytmMIDICodec.noteOnBytes(channel: ch, note: UInt8(t - 1), velocity: velocity), to: dest)
            }
            try? await Task.sleep(for: .milliseconds(90))
            for t in targets {
                let ch = profile.channel(forTrack: t)
                await RytmMIDIService.shared.sendBytes(RytmMIDICodec.noteOffBytes(channel: ch, note: UInt8(t - 1)), to: dest)
            }
        }
    }

    func triggerChromaticNote(semitoneOffset: Int, velocity: UInt8 = 104) {
        let quantized = musicalScale.quantize(semitone: semitoneOffset, root: musicalRoot)
        let note = UInt8(RytmParameter.clamp(36 + chromaticOctave * 12 + quantized, min: 12, max: 84))
        if filterFollowsNote && rigMode != .analogFour {
            let scaledCutoff = RytmParameter.clamp(48 + semitoneOffset * 2, min: 16, max: 127)
            updateParameter(trackNumber: selectedTrackNumber, pageKind: .filter, paramIndex: 4, newValue: scaledCutoff)
        }
        let ch = rigMode == .analogFour ? UInt8(RytmParameter.clamp(selectedA4TrackNumber - 1, min: 0, max: 5)) : midiProfile.channel(forTrack: selectedTrackNumber)
        let dest = rigMode == .analogFour ? (a4MIDIOutputID ?? midiProfile.selectedOutputID) : midiProfile.selectedOutputID
        Task {
            await RytmMIDIService.shared.sendBytes(RytmMIDICodec.noteOnBytes(channel: ch, note: note, velocity: velocity), to: dest)
            try? await Task.sleep(for: .milliseconds(120))
            await RytmMIDIService.shared.sendBytes(RytmMIDICodec.noteOffBytes(channel: ch, note: note), to: dest)
        }
    }
}
