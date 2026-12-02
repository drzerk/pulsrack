import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import ColliderKit

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            RytmHardwareTopBar()

            ScrollView {
                HStack(alignment: .top, spacing: Space.lg) {
                    RytmPadMatrixDeckView()

                    rightHardwareDeck
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(Space.margin)
                .gridArea("faceplate-page", inset: Space.margin)
            }
            .background(StudioSurface.chassis)

            RytmStepSequencerStripView()
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let first = urls.first else { return false }
            FilePanels.importURL(first, into: model)
            return true
        }
        .noInitialFocus()
        .task {
            AgentRouter.model = model
            AgentSocket.listen { AgentRouter.handle($0) }
            SeedData.insertIfRequested(into: model)
            model.bootstrapLibraryIfNeeded()
            model.refreshMIDIPorts()
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }

    @ViewBuilder
    private var rightHardwareDeck: some View {
        switch model.sidebar ?? .kit {
        case .kit:
            KitWorkspaceView()
        case .pattern:
            PatternWorkspaceView()
        case .scenes:
            ScenesWorkspaceView()
        case .mixer:
            MixerWorkspaceView()
        case .snapshots:
            SnapshotsWorkspaceView()
        }
    }
}

/// Native AppKit open/save panels for `.imazingapp`, Collider preset directories, and `.syx` SysEx dumps.
@MainActor
enum FilePanels {
    static func openImportPanel(into model: AppModel) {
        let panel = NSOpenPanel()
        panel.title = "Import Collider Archive or SysEx File"
        panel.message = "Choose Collider.imazingapp, a Collider Documents folder, or an Analog Rytm .syx dump."
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            importURL(url, into: model)
        }
    }

    static func importURL(_ url: URL, into model: AppModel) {
        if url.pathExtension.lowercased() == "syx",
           let data = try? Data(contentsOf: url),
           let kit = RytmMIDICodec.importKitSysEx(data) {
            model.pushUndoSnapshot()
            let doc = KitDocument(kit: kit)
            model.container.mainContext.insert(doc)
            try? model.container.mainContext.save()
            model.loadKitDocument(doc)
            return
        }
        model.importColliderArchive(from: url)
    }

    static func exportActiveKitSyx(from model: AppModel) {
        let panel = NSSavePanel()
        panel.title = "Export Kit as SysEx (.syx)"
        panel.nameFieldStringValue = "\(model.liveKit.name).syx"
        panel.allowedContentTypes = [UTType(filenameExtension: "syx") ?? .data]
        if panel.runModal() == .OK, let url = panel.url,
           let syx = try? RytmMIDICodec.exportKitSysEx(model.liveKit, slot: 0, workbuffer: true) {
            try? syx.write(to: url)
            model.statusMessage = "Exported \(url.lastPathComponent)"
        }
    }
}
