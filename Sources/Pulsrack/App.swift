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
                Button("Toggle Dark Mode") { ThemeStore.shared.toggleDarkMode() }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                Picker("Appearance", selection: Bindable(ThemeStore.shared).mode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                Divider()
            }

            CommandGroup(replacing: .newItem) {
                Button("New Kit") { model.createNewKit() }
                    .keyboardShortcut("n")
                Button("Duplicate Active Kit") { model.duplicateActiveKit() }
                    .keyboardShortcut("d")
                Divider()
                Button("Import MIDI into Pattern…") {
                    if let url = FilePanels.openMIDI("Import MIDI into the Pattern") { model.importMIDI(url) }
                }
                .keyboardShortcut("i", modifiers: [.command, .option])
                Button("Import Collider Archive…") { FilePanels.openImportPanel(into: model) }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                Button("Export Kit SysEx (.syx)…") { FilePanels.exportActiveKitSyx(from: model) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
            }

            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { model.undo() }
                    .keyboardShortcut("z")
                    .disabled(!model.canUndo)
                Button("Redo") { model.redo() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!model.canRedo)
            }

            CommandGroup(replacing: .help) {
                Button("Pulsrack Help") { model.showHelp = true }
                    .keyboardShortcut("?")
                Button("Setup Assistant…") { model.showSetupAssistant = true }
            }

            CommandMenu("Set") {
                Button("Add Current Kit and Pattern to Set") { model.addCurrentToSetlist() }
                    .keyboardShortcut("a", modifiers: [.command, .option])
                Button("Stage View") { model.startPerforming() }
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                Button("Keep Version Now") { model.keepVersions(reason: "Kept by hand") }
                    .keyboardShortcut("s")
                Button("Save Current Pattern to Library") { model.saveCurrentPatternToLibrary() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
            }

            CommandMenu("Record") {
                Button("Start or Stop Recording") { model.toggleRecording() }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                Button("Show Recordings") { model.recorder.revealTakes() }
                Divider()
                Button("Auto Mix for Live…") { model.showAutoMix = true }
                    .keyboardShortcut("m", modifiers: [.command, .option])
                    .disabled(model.levelsLocked)
            }

            CommandMenu("Sounds") {
                Button("Import Sounds…") { FilePanels.openSoundImport(into: model) }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                Button("Save Selected Track as Sound") { model.saveTrackAsSound() }
                    .keyboardShortcut("s", modifiers: [.command, .option])
                Button("Load Sound onto Selected Track") { model.loadSelectedSound() }
                    .keyboardShortcut("l", modifiers: [.command, .option])
                    .disabled(model.selectedSoundID == nil)
                Divider()
                Button("Send Sound to Selected Track on Rytm") { model.sendSelectedSoundToRytm() }
                    .keyboardShortcut("p", modifiers: [.command, .option])
                    .disabled(model.selectedSoundID == nil)
                Button("Get Selected Track's Sound from Rytm") { model.getTrackSoundFromRytm() }
                    .keyboardShortcut("g", modifiers: [.command, .option])
                Button("Get Sound Pool from Rytm") { model.getSoundPoolFromRytm() }
                Divider()
                Button("Export Shown Sounds (.syx)…") { FilePanels.exportSounds(from: model) }
            }

            CommandMenu("Studio") {
                ForEach(SidebarItem.allCases) { item in
                    Button(item.title) { model.sidebar = item }
                        .keyboardShortcut(item.shortcutKey, modifiers: [.command])
                }
                Divider()
                Button("Toggle Integrated AI Co-Pilot") { model.showAICoPilot.toggle() }
                    .keyboardShortcut("k")
                Button("Switch Rig: Rytm / Analog Four / Dual") {
                    let all = RigMode.allCases
                    let idx = all.firstIndex(of: model.rigMode) ?? 0
                    model.rigMode = all[(idx + 1) % all.count]
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                Divider()
                Button("Roll Active Flavor") { model.rollSelectedFlavor() }
                    .keyboardShortcut("r")
                Button("Apply Dilla Humanize") { model.humanizePattern() }
                    .keyboardShortcut("h", modifiers: [.command, .shift])
                Button("Commit Performances to Kit") { model.commitPerformancesToKit() }
                    .keyboardShortcut(.return, modifiers: [.command])
                Divider()
                Button("Toggle Selected Track Lock") { model.toggleTrackLock(model.selectedTrackNumber) }
                    .keyboardShortcut("l")
                Divider()
                Button("Push Kit to Rytm Workbuffer") { model.pushKitToRytmWorkbuffer() }
                    .keyboardShortcut("p", modifiers: [.command, .shift])
                Button("Pull Kit from Rytm Workbuffer") { model.requestKitFromRytmWorkbuffer() }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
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
            NSLog("Pulsrack could not copy the old data: %@", error.localizedDescription)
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
            fatalError("Could not open the database at \(url.path): \(error)")
        }
    }
}
