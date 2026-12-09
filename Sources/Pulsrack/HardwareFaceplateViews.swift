import AppKit
import SwiftData
import SwiftUI
import PulsrackKit

// MARK: - Top bar: Kit library, transfer, status, rig

struct TopBar: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \KitDocument.updatedAt, order: .reverse) private var kitDocs: [KitDocument]
    @State private var showKitPopover = false

    var body: some View {
        @Bindable var model = model

        HStack(spacing: Space.sm) {
            Button { showKitPopover.toggle() } label: {
                Label("Kits (\(kitDocs.count))", systemImage: "square.stack")
            }
            .popover(isPresented: $showKitPopover, arrowEdge: .bottom) { kitLibraryPopover }

            Toggle(isOn: $model.midiReadOnly) {
                Label("Nur Lesen", systemImage: model.midiReadOnly ? "lock.fill" : "lock.open")
            }
            .toggleStyle(.button)
            .fixedSize()
            .help(model.midiReadOnly ? "Pulsrack ändert nichts an den Geräten (⌥⌘W)" : "Pulsrack darf an die Geräte senden (⌥⌘W)")

            TransportControls()

            ControlGroup {
                Button("Kit holen") { model.requestKitFromRytmWorkbuffer() }
                    .help("Das Kit im Arbeitsspeicher des Rytm lesen (⇧⌘G)")
                Button("Kit senden") { model.pushKitToRytmWorkbuffer() }
                    .help("Dieses Kit in den Arbeitsspeicher des Rytm schreiben. Sein Kit wird vorher gesichert (⇧⌘P)")
            }
            .fixedSize()
            .disabled(model.isSysExBusy)
            ControlGroup {
                Button("Pattern holen") { model.requestPatternFromRytmWorkbuffer() }
                    .help("Das Pattern im Arbeitsspeicher des Rytm lesen")
                Button("Pattern senden") { model.pushPatternToRytmWorkbuffer() }
                    .help("Dieses Pattern in den Arbeitsspeicher des Rytm schreiben. Sein Pattern wird vorher gesichert")
            }
            .fixedSize()
            .disabled(model.isSysExBusy)

            Text(model.statusMessage)
                .font(.studio)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .help(model.statusMessage)

            Picker("Gerät", selection: $model.rigMode) {
                ForEach(RigMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Menu("\(model.musicalRoot.label) \(model.musicalScale.title)") {
                Picker("Grundton", selection: $model.musicalRoot) {
                    ForEach(MusicalRoot.allCases) { Text($0.label).tag($0) }
                }
                Picker("Tonleiter", selection: $model.musicalScale) {
                    ForEach(MusicalScale.allCases) { Text($0.title).tag($0) }
                }
            }
            .fixedSize()
        }
        .controlSize(.small)
        .padding(.horizontal, Space.sm)
        .frame(height: 40)
        .background(StudioSurface.cardHeader)
        .overlay(alignment: .bottom) {
            Rectangle().fill(StudioSurface.hairline).frame(height: 1)
        }
    }

    private var kitLibraryPopover: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack {
                Text("Kit-Bibliothek (\(kitDocs.count))")
                    .font(.headline)
                Spacer()
                Button("Neu") { model.createNewKit() }.controlSize(.small)
                Button("Importieren…") { FilePanels.openImportPanel(into: model) }.controlSize(.small)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(kitDocs) { doc in
                        Button {
                            model.loadKitDocument(doc)
                            showKitPopover = false
                        } label: {
                            HStack {
                                Text(doc.title).font(.studio.weight(.semibold)).lineLimit(1)
                                Spacer()
                                Text(doc.summary).font(.system(size: 11).monospaced()).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .padding(.horizontal, Space.sm)
                            .padding(.vertical, Space.xs)
                            .background(model.selectedKitDocID == doc.id ? StudioSurface.green.opacity(0.22) : Color.clear, in: RoundedRectangle(cornerRadius: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(width: 340, height: 300)
        }
        .padding(Space.md)
    }
}

// MARK: - Iconic Pulsrack K1..K12 Snapshot & Pink-to-Cyan Morph Strip

struct SnapshotStrip: View {
    @Environment(AppModel.self) private var model
    var usePatternSnapshots: Bool = false

    var body: some View {
        HStack(spacing: 2) {
            // Pink-to-Cyan horizontal Morph ribbon (from 01_kit.png!)
            GeometryReader { geo in
                let w = max(24, geo.size.width)
                ZStack {
                    LinearGradient(
                        colors: [StudioSurface.blue, StudioSurface.blue],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .opacity(0.85)

                    Rectangle()
                        .fill(Color.white)
                        .frame(width: 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, min(max(0, CGFloat(model.morphPosition) * (w - 4)), w - 4)) // grid: ok live morph cursor

                    Text("\(Int((model.morphPosition * 127).rounded()))")
                        .font(.studioSmall.monospacedDigit().weight(.heavy))
                        .foregroundStyle(.white)
                }
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { d in
                        model.scrubMorph(to: Double(d.location.x / w))
                    }
                )
            }
            .frame(width: 128, height: 28)

            ForEach(0..<12, id: \.self) { idx in
                let prefix = usePatternSnapshots ? "P" : "K"
                let occupied = usePatternSnapshots ? (model.patternSnapshots[idx] != nil) : (model.liveBank.slots[idx] != nil)
                let isPrimary = !usePatternSnapshots && model.liveBank.slotA == idx

                Button {
                    if usePatternSnapshots {
                        if NSEvent.modifierFlags.contains(.option) || model.patternSnapshots[idx] == nil {
                            model.patternSnapshots[idx] = model.livePattern
                            model.statusMessage = "Pattern P\(idx + 1) gespeichert"
                        } else if let p = model.patternSnapshots[idx] {
                            model.pushUndoSnapshot()
                            model.livePattern = p
                            model.statusMessage = "Pattern P\(idx + 1) geladen"
                        }
                    } else {
                        if NSEvent.modifierFlags.contains(.option) || model.liveBank.slots[idx] == nil {
                            model.captureSnapshot(slot: idx)
                        } else {
                            model.liveBank.slotA = idx
                            model.recallSnapshot(slot: idx)
                        }
                    }
                } label: {
                    Text("\(prefix)\(idx + 1)")
                        .font(.studioSmall.weight(.bold).monospacedDigit())
                        .foregroundStyle(isPrimary ? Color.black : (occupied ? StudioSurface.amber : .secondary))
                        .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 2)
                                .fill(isPrimary ? StudioSurface.amber : StudioSurface.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 2)
                                .strokeBorder(occupied ? StudioSurface.amber.opacity(0.55) : StudioSurface.hairline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .help("\(prefix)\(idx + 1) — Klick ruft ab, Option-Klick speichert \(usePatternSnapshots ? "das Pattern" : "das Kit")")
            }

            Button("Widerrufen", systemImage: "arrow.uturn.backward") { model.undo() }
                .labelStyle(.iconOnly)
                .help("Widerrufen (⌘Z)")
                .font(.studioSmall.weight(.heavy))
                .foregroundStyle(model.canUndo ? StudioSurface.amber : .secondary.opacity(0.4))
                .frame(width: 48, height: 28)
                .buttonStyle(.plain)
                .disabled(!model.canUndo)

            Button("Wiederholen", systemImage: "arrow.uturn.forward") { model.redo() }
                .labelStyle(.iconOnly)
                .help("Wiederholen (⇧⌘Z)")
                .font(.studioSmall.weight(.heavy))
                .foregroundStyle(model.canRedo ? StudioSurface.amber : .secondary.opacity(0.4))
                .frame(width: 48, height: 28)
                .buttonStyle(.plain)
                .disabled(!model.canRedo)
        }
        .frame(height: 28)
    }
}

// MARK: - Integrated AI Live-Act Co-Pilot Slide-In Panel (Gemini · OpenAI · Anthropic · Local Ollama)

struct AICoPilotDrawerView: View {
    @Environment(AppModel.self) private var model
    private var ai = AICoPilotController.shared
    @State private var inputPrompt: String = ""

    private let quickPrompts: [(String, String)] = [
        ("134 Hypnotic Set", "134 BPM Hypnotic Techno in F-Moll mit Rytm Kick & 5/16 Hats + Analog Four Berlin Lead"),
        ("Acid + Electro", "130 BPM Electro & 303 Acid Bassline in C Phrygian auf Rytm SY Raw & Analog Four"),
        ("Dub Chords + Dilla", "120 BPM Deep Dub Chords in G-Moll auf Analog Four + Rytm Dark Flavor & Dilla Humanize"),
        ("IDM + HH Lab", "140 BPM IDM Breakbeat mit Rytm HH Lab & Analog Four FM Pluck"),
        ("Live Breakdown", "Filter Breakdown Sweep mit weitem Dub Delay & Reverb Throw"),
    ]

    var body: some View {
        @Bindable var ai = ai

        VStack(alignment: .leading, spacing: Space.sm) {
            // Header + Provider Picker
            HStack {
                Label("AI LIVE CO-PILOT", systemImage: "sparkles")
                    .font(.studio.weight(.heavy))
                    .foregroundStyle(StudioSurface.violet)
                Spacer()
                Picker("Dienst", selection: Binding(
                    get: { ai.provider },
                    set: { ai.switchProvider($0) }
                )) {
                    ForEach(AIProviderKind.allCases) { p in
                        Text(p.rawValue).tag(p)
                    }
                }
                .labelsHidden()
                .controlSize(.mini)
                .frame(width: 144)
            }

            TextField("Modell (\(ai.provider.defaultModel))", text: $ai.modelName)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .font(.studio.monospaced())

            if ai.provider != .ollama {
                SecureField("API-Key (optional — Offline-Engine aktiv)", text: $ai.apiKey)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .font(.studio)
                if ai.provider == .openai {
                    Link("Bei OpenAI anmelden und API-Key erstellen", destination: URL(string: "https://platform.openai.com/api-keys")!)
                        .controlSize(.small)
                }
            }

            // Instant Live-Act Macro Chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.xs) {
                    ForEach(quickPrompts, id: \.0) { chip in
                        Button(chip.0) {
                            ai.sendPrompt(chip.1, model: model)
                        }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, Space.sm)
                        .padding(.vertical, Space.xs)
                        .background(StudioSurface.violet.opacity(0.22), in: RoundedRectangle(cornerRadius: Radius.xs))
                        .overlay(RoundedRectangle(cornerRadius: Radius.xs).strokeBorder(StudioSurface.violet.opacity(0.5), lineWidth: 1))
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()

            // Conversation & Executed Hardware Actions Log
            ScrollView {
                VStack(alignment: .leading, spacing: Space.sm) {
                    ForEach(ai.messages) { turn in
                        VStack(alignment: .leading, spacing: Space.xs) {
                            Text(turn.role == .user ? "DU" : "DIRIGENT")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(turn.role == .user ? StudioSurface.cyan : StudioSurface.violet)

                            Text(turn.text)
                                .font(.studio)
                                .foregroundStyle(.primary)

                            if !turn.toolBadges.isEmpty {
                                FlowBadgesRow(badges: turn.toolBadges)
                            }
                        }
                        .padding(Space.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(StudioSurface.tileDark, in: RoundedRectangle(cornerRadius: Radius.xs))
                    }
                }
            }
            .frame(maxHeight: .infinity)

            // Prompt Input
            HStack(spacing: Space.xs) {
                TextField("Steuere Rytm & Analog Four…", text: $inputPrompt)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { submit() }

                Button {
                    submit()
                } label: {
                    Image(systemName: ai.isBusy ? "hourglass" : "arrow.up.circle.fill")
                        .font(.title3)
                        .foregroundStyle(StudioSurface.violet)
                }
                .buttonStyle(.plain)
                .disabled(ai.isBusy)
            }
        }
        .padding(Space.md)
        .frame(width: StudioLayout.aiDrawerWidth)
        .frame(maxHeight: .infinity)
        .background(StudioSurface.card)
        .overlay(alignment: .leading) {
            Rectangle().fill(StudioSurface.hairline).frame(width: 1)
        }
    }

    private func submit() {
        let p = inputPrompt
        inputPrompt = ""
        ai.sendPrompt(p, model: model)
    }
}

private struct FlowBadgesRow: View {
    let badges: [String]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Space.xs) {
                ForEach(badges, id: \.self) { b in
                    Text("⚡ \(b)")
                        .font(.system(size: 11, weight: .bold).monospaced())
                        .padding(.horizontal, Space.xs)
                        .padding(.vertical, 2)
                        .background(StudioSurface.green.opacity(0.22), in: RoundedRectangle(cornerRadius: 2))
                        .foregroundStyle(StudioSurface.green)
                }
            }
        }
    }
}
