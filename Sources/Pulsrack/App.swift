import AppKit
import SwiftData
import SwiftUI
import PulsrackKit

struct PulsrackApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel(container: Store.makeContainer())

    var body: some Scene {
        Window("Pulsrack", id: "main") {
            ContentView()
                .environment(model)
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
                .frame(minWidth: 1120, minHeight: 720)
        }
        .modelContainer(model.container)
        .defaultSize(width: 1380, height: 860)
        .windowToolbarStyle(.unified)
        .commands {

            CommandGroup(before: .toolbar) {
                Button("Dunkelmodus umschalten") { ThemeStore.shared.toggleDarkMode() }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                Picker("Erscheinungsbild", selection: Bindable(ThemeStore.shared).mode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Divider()
            }

            CommandGroup(replacing: .newItem) {
                Button("Neues Kit") { model.createNewKit() }
                    .keyboardShortcut("n")
                Button("Aktives Kit duplizieren") { model.duplicateActiveKit() }
                    .keyboardShortcut("d")
                Divider()
                Button("MIDI ins Pattern importieren…") {
                    if let url = FilePanels.openMIDI("MIDI ins Pattern importieren") { model.importMIDI(url) }
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
                Button("Collider-Archiv importieren…") { FilePanels.openImportPanel(into: model) }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                Button("Kit als SysEx exportieren (.syx)…") { FilePanels.exportActiveKitSyx(from: model) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
            }

            CommandGroup(replacing: .undoRedo) {
                Button("Widerrufen") { model.undo() }
                    .keyboardShortcut("z")
                    .disabled(!model.canUndo)
                Button("Wiederholen") { model.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!model.canRedo)
            }

            CommandGroup(replacing: .help) {
                Button("Pulsrack-Hilfe") { model.showHelp = true }
                    .keyboardShortcut("?")
                Button("Einrichtungs-Assistent…") { model.showSetupAssistant = true }
            }

            CommandMenu("Setlist") {
                Button("Aktuelles Kit und Pattern zur Setlist") { model.addCurrentToSetlist() }
                    .keyboardShortcut("a", modifiers: [.command, .option])
                Button("Live-Set aus aktuellem Pattern bauen") {
                    if model.buildSetFromCurrent() != nil { model.sidebar = .setlist }
                }
                .keyboardShortcut("b", modifiers: [.command, .option])
                Button("Wellen-Set aus aktuellem Pattern bauen") {
                    if model.buildSetFromCurrent(arc: .waves) != nil { model.sidebar = .setlist }
                }
                .keyboardShortcut("b", modifiers: [.command, .option, .shift])
                Button("Show für Rytm und Four bauen (80 Minuten)") {
                    if model.buildShowFromCurrent() != nil { model.sidebar = .setlist }
                }
                .keyboardShortcut("n", modifiers: [.command, .option])
                Button("Bühnenansicht") { model.startPerforming() }
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                Button("Version jetzt sichern") { model.keepVersions(reason: "Von Hand gesichert") }
                    .keyboardShortcut("s")
                Button("Aktuelles Pattern in die Bibliothek") { model.saveCurrentPatternToLibrary() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
            }

            CommandMenu("Aufnahme") {
                Button("Aufnahme starten oder stoppen") { model.toggleRecording() }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                Button("Aufnahmen zeigen") { model.recorder.revealTakes() }
                Divider()
                Button("Auto-Mix für Live…") { model.showAutoMix = true }
                    .keyboardShortcut("m", modifiers: [.command, .option])
                    .disabled(model.levelsLocked)
            }

            CommandMenu("Sounds") {
                Button("Sounds importieren…") { FilePanels.openSoundImport(into: model) }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                Button("Sound der gewählten Spur speichern") { model.saveTrackAsSound() }
                    .keyboardShortcut("s", modifiers: [.command, .option])
                Button("Sound auf gewählte Spur laden") { model.loadSelectedSound() }
                    .keyboardShortcut("l", modifiers: [.command, .option])
                    .disabled(model.selectedSoundID == nil)
                Divider()
                Button("Sound an die gewählte Spur am Rytm senden") { model.sendSelectedSoundToRytm() }
                    .keyboardShortcut("p", modifiers: [.command, .option])
                    .disabled(model.selectedSoundID == nil)
                Button("Sound der gewählten Spur vom Rytm holen") { model.getTrackSoundFromRytm() }
                    .keyboardShortcut("g", modifiers: [.command, .option])
                Button("Sound-Pool vom Rytm holen") { model.getSoundPoolFromRytm() }
                Divider()
                Button("Gezeigte Sounds exportieren (.syx)…") { FilePanels.exportSounds(from: model) }
            }

            DeviceCommands(model: model)
            TransportCommands(model: model)

            CommandMenu("Studio") {
                ForEach(SidebarItem.allCases) { item in
                    Button(item.title) { model.sidebar = item }
                        .keyboardShortcut(item.shortcutKey, modifiers: [.command])
                }
                Divider()
                Button("KI-Co-Pilot ein- und ausblenden") { model.showAICoPilot.toggle() }
                    .keyboardShortcut("k")
                Button("Gerät wechseln: Rytm / Analog Four / Beide") {
                    let all = RigMode.allCases
                    let idx = all.firstIndex(of: model.rigMode) ?? 0
                    model.rigMode = all[(idx + 1) % all.count]
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                Divider()
                Button("Aktiven Flavor würfeln") { model.rollSelectedFlavor() }
                    .keyboardShortcut("r")
                Button("Dilla-Humanize anwenden") { model.humanizePattern() }
                    .keyboardShortcut("h", modifiers: [.command, .shift])
                Button("Performances ins Kit übernehmen") { model.commitPerformancesToKit() }
                    .keyboardShortcut(.return, modifiers: [.command])
                Divider()
                Button("Sperre der gewählten Spur umschalten") { model.toggleTrackLock(model.selectedTrackNumber) }
                    .keyboardShortcut("l")
                Divider()
                Button("Kit an den Rytm senden") { model.pushKitToRytmWorkbuffer() }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                Button("Kit vom Rytm holen") { model.requestKitFromRytmWorkbuffer() }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                Button("Letztes Senden zurückholen") { model.undoLastSend() }
                    .keyboardShortcut("z", modifiers: [.command, .option])
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .themed()
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        ThemeStore.shared.applyMode()
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    static weak var model: AppModel?

    /// A running clock or sequencer is stopped first; then the app quits. Cancelling and quitting again
    /// keeps the main queue free while Stop goes out.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model = Self.model, model.transportState.isPlaying || model.transportState.isClockRunning else { return .terminateNow }
        model.onTransport { model in
            await model.transport.halt()
            model.transportState = await model.transport.state
            sender.terminate(nil)
        }
        return .terminateCancel
    }

    /// Saves what must survive the quit.
    static var onQuit: (() -> Void)?

    func applicationWillTerminate(_ notification: Notification) {
        Self.onQuit?()
        if SelfTest.requested { exit(SelfTest.exitCode) }
    }
}

/// Persistent SwiftData container at ~/Library/Application Support/Pulsrack/Pulsrack.store (overridable via APP_STORE).
enum Store {
    static var isOverridden: Bool {
        !(ProcessInfo.processInfo.environment["APP_STORE"] ?? "").isEmpty
    }

    /// The user's database. The first use brings the data over from when the app was called Collider;
    /// if that fails, the old database stays in use rather than an empty new one.
    private static let home: URL = {
        let dir = URL.applicationSupportDirectory.appending(path: LegacyData.newName, directoryHint: .isDirectory)
        let old = URL.applicationSupportDirectory.appending(path: LegacyData.oldName, directoryHint: .isDirectory)
        LegacyData.adoptSettings(from: "com.benjaminerk.collider", into: .standard)
        do {
            try LegacyData.migrate(from: old, to: dir)
        } catch {
            NSLog("Pulsrack konnte die alten Daten nicht kopieren: %@", error.localizedDescription)
            return old.appending(path: "\(LegacyData.oldName).store")
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "\(LegacyData.newName).store")
    }()

    static var url: URL {
        if let path = ProcessInfo.processInfo.environment["APP_STORE"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return home
    }

    static func makeContainer() -> ModelContainer {
        do {
            return try ModelContainer(
                for: KitDocument.self, SnapshotBankDocument.self, PatternDocument.self, ProjectDocument.self, SoundDocument.self,
                VersionDocument.self, SetlistDocument.self,
                configurations: ModelConfiguration(url: url)
            )
        } catch {
            fatalError("Die Datenbank unter \(url.path) lässt sich nicht öffnen: \(error)")
        }
    }
}
