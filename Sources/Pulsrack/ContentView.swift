import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import PulsrackKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            TopBar()

            HStack(spacing: 0) {
                NavigationRail()

                activePageView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if model.showAICoPilot {
                    AICoPilotDrawerView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StudioSurface.chassis)
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let first = urls.first else { return false }
            FilePanels.importURL(first, into: model)
            return true
        }
        .noInitialFocus()
        .overlay { if model.isPerforming { PerformView() } }
        .sheet(isPresented: Bindable(model).showAutoMix) { AutoMixView() }
        .sheet(isPresented: Bindable(model).showSetupAssistant) { SetupAssistant() }
        .sheet(isPresented: Bindable(model).showHelp) { HelpSheet() }
        .task {
            AgentRouter.model = model
            AgentSocket.listen { AgentRouter.handle($0) }
            SeedData.insertIfRequested(into: model)
            model.bootstrapLibraryIfNeeded()
            model.beginSession()
            model.refreshMIDIPorts()
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }

    @ViewBuilder
    private var activePageView: some View {
        switch model.sidebar ?? .kit {
        case .kit:
            if model.rigMode == .analogFour {
                A4WorkspaceView()
            } else {
                KitWorkspaceView()
            }
        case .mixer:
            MixerWorkspaceView()
        case .chromatic:
            ChromaticWorkspaceView()
        case .pattern:
            PatternWorkspaceView()
        case .scenes:
            ScenesWorkspaceView()
        case .live:
            LiveWorkspaceView()
        case .projects:
            ProjectsWorkspaceView()
        case .sounds:
            SoundPoolWorkspaceView()
        case .record:
            RecordWorkspaceView()
        case .studio:
            StudioWorkspaceView()
        case .setlist:
            SetlistWorkspaceView()
        case .library:
            LibraryWorkspaceView()
        case .history:
            HistoryWorkspaceView()
        }
    }
}

/// Native AppKit open/save panels for `.pulsrackproj`, Elektron `.syx` (Project, Pattern, Kit), and `Collider.imazingapp`.
@MainActor
enum FilePanels {
    static func openImportPanel(into model: AppModel) {
        let panel = NSOpenPanel()
        panel.title = "Import Elektron Project (.syx / .pulsrackproj) or Collider Archive"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            importURL(url, into: model)
        }
    }

    static func importURL(_ url: URL, into model: AppModel) {
        let ext = url.pathExtension.lowercased()
        if ext == "pulsrackproj" || ext == "colliderproj" || ext == "proj",
           let data = try? Data(contentsOf: url),
           let proj = try? ProjectOrganizer.importProjectJSON(data) {
            model.projectA = proj
            if let k = proj.rytmKits.first { model.liveKit = k }
            if let ak = proj.a4Kits.first { model.liveA4Kit = ak }
            model.statusMessage = "Imported Project '\(proj.name)'"
            return
        }
        if ext == "mid" || ext == "midi" {
            model.importMIDI(url)
            model.sidebar = .pattern
            return
        }
        if ext == "arsnd" {
            model.importSounds(from: [url])
            model.sidebar = .sounds
            return
        }
        if ext == "syx", let data = try? Data(contentsOf: url) {
            let sounds = SoundFiles.sounds(in: data, origin: url.deletingPathExtension().lastPathComponent)
            let added = model.addSounds(sounds)
            if !sounds.isEmpty, !ProjectOrganizer.splitSysExFrames(data).contains(where: { ElektronSysEx.parse($0).map { $0.object != .sound } ?? true }) {
                model.sidebar = .sounds
                model.statusMessage = "Added \(added) of \(sounds.count) Sounds to the Sound Pool"
                return
            }
            let frames = ProjectOrganizer.splitSysExFrames(data)
            let dump = frames.count == 1 ? ElektronSysEx.parse(frames[0]) : nil
            if let dump, dump.object == .kit { model.deviceKit = dump }
            let hardwareKit = dump.flatMap { $0.object == .kit ? RytmDeviceKit(raw: $0.raw)?.kit() : nil }
            if frames.count == 1, let singleKit = hardwareKit ?? RytmMIDICodec.importKitSysEx(data) {
                model.pushUndoSnapshot()
                let doc = KitDocument(kit: singleKit)
                model.container.mainContext.insert(doc)
                try? model.container.mainContext.save()
                model.loadKitDocument(doc)
                return
            }
            let importedProj = ProjectOrganizer.importSysExBundle(data, fallbackName: url.deletingPathExtension().lastPathComponent)
            model.projectB = importedProj
            model.sidebar = .projects
            model.statusMessage = "Imported SysEx Bundle into Project B (\(importedProj.populatedSlotCount) patterns, \(importedProj.rytmKits.count) kits, \(added) new Sounds)"
            return
        }
        model.importColliderArchive(from: url)
    }

    static func importProjectFile(into model: AppModel, targetIsA: Bool) {
        let panel = NSOpenPanel()
        panel.title = "Import Project into \(targetIsA ? "Project A" : "Project B")"
        panel.canChooseFiles = true
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            let proj: ElektronProject
            if url.pathExtension.lowercased() == "syx" {
                model.addSounds(SoundFiles.sounds(in: data, origin: url.deletingPathExtension().lastPathComponent))
                proj = ProjectOrganizer.importSysExBundle(data, fallbackName: url.deletingPathExtension().lastPathComponent)
            } else if let decoded = try? ProjectOrganizer.importProjectJSON(data) {
                proj = decoded
            } else {
                model.importColliderArchive(from: url)
                return
            }
            if targetIsA { model.projectA = proj } else { model.projectB = proj }
            model.statusMessage = "Loaded '\(proj.name)' into \(targetIsA ? "Project A" : "Project B")"
        }
    }

    static func exportProjectFile(_ project: ElektronProject, asSysEx: Bool, model: AppModel) {
        let panel = NSSavePanel()
        let ext = asSysEx ? "syx" : "pulsrackproj"
        panel.title = asSysEx ? "Export Pulsrack Project Bundle (.syx, for Pulsrack only)" : "Export Pulsrack Dual-Rig Project (.pulsrackproj)"
        panel.nameFieldStringValue = "\(project.name).\(ext)"
        panel.allowedContentTypes = [UTType(filenameExtension: ext) ?? .data]
        if panel.runModal() == .OK, let url = panel.url {
            let outData = asSysEx
                ? (try? ProjectOrganizer.exportProjectSysExBundle(project))
                : (try? ProjectOrganizer.exportProjectJSON(project))
            if let outData {
                try? outData.write(to: url)
                model.statusMessage = "Exported \(url.lastPathComponent) (\(outData.count) bytes)"
            }
        }
    }

    static func openSoundImport(into model: AppModel) {
        let panel = NSOpenPanel()
        panel.title = "Import Sounds (.arsnd, .syx or folders)"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            model.importSounds(from: panel.urls)
            model.sidebar = .sounds
        }
    }

    static func exportSounds(from model: AppModel) {
        let sounds = model.shownSounds().compactMap(\.sound)
        let exportable = sounds.filter { $0.deviceRaw != nil }.prefix(128)
        guard !exportable.isEmpty else {
            model.statusMessage = "None of the shown Sounds has device data to export."
            return
        }
        let panel = NSSavePanel()
        panel.title = "Export Sounds as Pool Slots 1–\(exportable.count) (.syx)"
        panel.message = "Sending this file to the Rytm overwrites those slots of the project's Sound Pool."
        panel.nameFieldStringValue = "Sounds.syx"
        panel.allowedContentTypes = [UTType(filenameExtension: "syx") ?? .data]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try SoundFiles.sysEx(Array(exportable)).write(to: url)
                model.statusMessage = "Exported \(exportable.count) of \(sounds.count) shown Sounds"
            } catch {
                model.statusMessage = "Could not export: \(error.localizedDescription)"
            }
        }
    }

    static func exportActiveKitSyx(from model: AppModel) {
        let panel = NSSavePanel()
        panel.title = "Export Kit as SysEx (.syx)"
        panel.nameFieldStringValue = "\(model.liveKit.name).syx"
        panel.allowedContentTypes = [UTType(filenameExtension: "syx") ?? .data]
        guard let syx = model.liveKitSysEx() else {
            model.statusMessage = "Get a Kit from the Rytm or open its .syx first; the export builds on it."
            return
        }
        if panel.runModal() == .OK, let url = panel.url {
            try? syx.write(to: url)
            model.statusMessage = "Exported \(url.lastPathComponent)"
        }
    }
}
