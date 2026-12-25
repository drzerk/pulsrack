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
        .confirmationDialog("Am Rytm wurde etwas geändert",
                            isPresented: Binding(get: { model.overwriteQuestion != nil }, set: { if !$0 { model.overwriteQuestion = nil } }),
                            presenting: model.overwriteQuestion) { object in
            Button("Trotzdem senden", role: .destructive) { model.sendAnyway(object) }
            Button("Abbrechen", role: .cancel) {}
        } message: { object in
            Text("Beim Senden wird das \(object.title) im Arbeitsspeicher ersetzt. Der jetzige Stand wird vorher gesichert.")
        }
        .alert("Senden nicht bestätigt",
               isPresented: Binding(get: { model.sendAlert != nil }, set: { if !$0 { model.sendAlert = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.sendAlert ?? "")
        }
        .task {
            AgentRouter.model = model
            AgentSocket.listen { AgentRouter.handle($0) }
            SeedData.insertIfRequested(into: model)
            model.upgradeStoredKits()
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
        panel.title = "Elektron-Projekt (.syx / .pulsrackproj) oder Collider-Archiv importieren"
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
            model.projectA = proj.current
            if let k = model.projectA.rytmKits.first { model.liveKit = k }
            if let ak = proj.a4Kits.first { model.liveA4Kit = ak }
            model.statusMessage = "Projekt „\(proj.name)“ importiert"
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
                model.statusMessage = "\(added) von \(sounds.count) Sounds in den Sound-Pool aufgenommen"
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
            model.statusMessage = "SysEx-Paket in Projekt B importiert (\(importedProj.populatedSlotCount) Patterns, \(importedProj.rytmKits.count) Kits, \(added) neue Sounds)"
            return
        }
        model.importColliderArchive(from: url)
    }

    static func importProjectFile(into model: AppModel, targetIsA: Bool) {
        let panel = NSOpenPanel()
        panel.title = "Projekt in \(targetIsA ? "Projekt A" : "Projekt B") importieren"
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
            if targetIsA { model.projectA = proj.current } else { model.projectB = proj.current }
            model.statusMessage = "„\(proj.name)“ in \(targetIsA ? "Projekt A" : "Projekt B") geladen"
        }
    }

    static func exportProjectFile(_ project: ElektronProject, asSysEx: Bool, model: AppModel) {
        let panel = NSSavePanel()
        let ext = asSysEx ? "syx" : "pulsrackproj"
        panel.title = asSysEx ? "Pulsrack-Projektpaket exportieren (.syx, nur für Pulsrack)" : "Pulsrack-Projekt exportieren (.pulsrackproj)"
        panel.nameFieldStringValue = "\(project.name).\(ext)"
        panel.allowedContentTypes = [UTType(filenameExtension: ext) ?? .data]
        if panel.runModal() == .OK, let url = panel.url {
            let outData = asSysEx
                ? (try? ProjectOrganizer.exportProjectSysExBundle(project))
                : (try? ProjectOrganizer.exportProjectJSON(project))
            if let outData {
                try? outData.write(to: url)
                model.statusMessage = "\(url.lastPathComponent) exportiert (\(outData.count) Bytes)"
            }
        }
    }

    static func openSoundImport(into model: AppModel) {
        let panel = NSOpenPanel()
        panel.title = "Sounds importieren (.arsnd, .syx oder Ordner)"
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
            model.statusMessage = "Keiner der gezeigten Sounds hat Gerätedaten zum Exportieren."
            return
        }
        let panel = NSSavePanel()
        panel.title = "Sounds als Pool-Plätze 1–\(exportable.count) exportieren (.syx)"
        panel.message = "Wird diese Datei an den Rytm gesendet, überschreibt sie diese Plätze im Sound-Pool des Projekts."
        panel.nameFieldStringValue = "Sounds.syx"
        panel.allowedContentTypes = [UTType(filenameExtension: "syx") ?? .data]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try SoundFiles.sysEx(Array(exportable)).write(to: url)
                model.statusMessage = "\(exportable.count) von \(sounds.count) gezeigten Sounds exportiert"
            } catch {
                model.statusMessage = "Export fehlgeschlagen: \(error.localizedDescription)"
            }
        }
    }

    static func exportActiveKitSyx(from model: AppModel) {
        let panel = NSSavePanel()
        panel.title = "Kit als SysEx exportieren (.syx)"
        panel.nameFieldStringValue = "\(model.liveKit.name).syx"
        panel.allowedContentTypes = [UTType(filenameExtension: "syx") ?? .data]
        guard let syx = model.liveKitSysEx() else {
            model.statusMessage = "Hole zuerst ein Kit vom Rytm oder öffne seine .syx; der Export baut darauf auf."
            return
        }
        if panel.runModal() == .OK, let url = panel.url {
            try? syx.write(to: url)
            model.statusMessage = "\(url.lastPathComponent) exportiert"
        }
    }
}
