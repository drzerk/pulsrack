import AppKit
import SwiftData
import SwiftUI
import ColliderKit

// MARK: - Authentic Collider Top Header Bar (GET/SEND KIT & PTN · 7 Page Dots · RYTM/A4/DUAL Rig · AI Co-Pilot)

struct ColliderTopChromeBar: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \KitDocument.updatedAt, order: .reverse) private var kitDocs: [KitDocument]
    @State private var showKitPopover = false

    var body: some View {
        @Bindable var model = model

        HStack(spacing: Space.md) {
            // Left: Iconic Collider colored SysEx / Library text actions
            HStack(spacing: Space.sm) {
                Button {
                    showKitPopover.toggle()
                } label: {
                    Text("KITS (\(kitDocs.count))")
                        .font(.system(size: 10, weight: .heavy).monospacedDigit())
                        .foregroundStyle(StudioSurface.colliderCyan)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showKitPopover, arrowEdge: .bottom) {
                    kitLibraryPopover
                }

                Button("GET KIT") { model.requestKitFromRytmWorkbuffer() }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.primary)
                    .buttonStyle(.plain)

                Button("SEND KIT") { model.pushKitToRytmWorkbuffer() }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(StudioSurface.colliderCrimson)
                    .buttonStyle(.plain)

                Button("GET PTN") { model.requestPatternFromRytmWorkbuffer() }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(StudioSurface.colliderCrimson)
                    .buttonStyle(.plain)

                Button("SEND PTN") { model.pushPatternToRytmWorkbuffer() }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(StudioSurface.colliderEmerald)
                    .buttonStyle(.plain)
            }

            Spacer(minLength: Space.sm)

            // Center: Signature Collider Page Dots + Compact Page Pills
            HStack(spacing: Space.sm) {
                ForEach(SidebarItem.allCases) { item in
                    let active = (model.sidebar ?? .kit) == item
                    Button {
                        model.sidebar = item
                    } label: {
                        HStack(spacing: Space.xs) {
                            Circle()
                                .fill(active ? Color.primary : Color.secondary.opacity(0.42))
                                .frame(width: Space.sm, height: Space.sm)
                            Text(item.shortTitle)
                                .font(.system(size: 9, weight: active ? .heavy : .semibold))
                                .foregroundStyle(active ? .primary : .secondary)
                        }
                        .padding(.horizontal, Space.xs)
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                    .help(Text(verbatim: "\(item.title) (⌘\(item.shortcutKey.character))"))
                }
            }

            Spacer(minLength: Space.sm)

            // Right: Unified Rig Switcher (RYTM · A4 · DUAL RIG) + Key/Scale + AI Co-Pilot
            HStack(spacing: Space.xs) {
                ForEach(RigMode.allCases) { rig in
                    let on = model.rigMode == rig
                    Button {
                        model.rigMode = rig
                    } label: {
                        Text(rig.rawValue)
                            .font(.system(size: 9, weight: .heavy))
                            .padding(.horizontal, Space.sm)
                            .padding(.vertical, Space.xs)
                            .background(
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(on ? rigColor(rig) : StudioSurface.tileDark)
                            )
                            .foregroundStyle(on ? Color.white : .secondary)
                    }
                    .buttonStyle(.plain)
                }

                Menu {
                    Section("Root Note") {
                        ForEach(MusicalRoot.allCases) { r in
                            Button(r.label) { model.musicalRoot = r }
                        }
                    }
                    Section("Musical Scale") {
                        ForEach(MusicalScale.allCases) { sc in
                            Button(sc.rawValue) { model.musicalScale = sc }
                        }
                    }
                } label: {
                    Label("\(model.musicalRoot.label) \(model.musicalScale.rawValue)", systemImage: "chevron.up.chevron.down")
                        .font(.system(size: 10, weight: .bold).monospaced())
                        .foregroundStyle(.primary)
                        .padding(.horizontal, Space.sm)
                        .padding(.vertical, Space.xs)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .fixedSize()

                Button {
                    ThemeStore.shared.toggleDarkMode()
                } label: {
                    Image(systemName: "circle.lefthalf.filled")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, Space.sm)
                        .padding(.vertical, Space.xs)
                        .background(RoundedRectangle(cornerRadius: 2).fill(StudioSurface.tileDark))
                }
                .buttonStyle(.plain)
                .help("Toggle Dark Mode (Shift-Command-D)")
                .accessibilityLabel("Toggle Dark Mode")

                Button {
                    withAnimation(Motion.quick) {
                        model.showAICoPilot.toggle()
                    }
                } label: {
                    HStack(spacing: Space.xs) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10, weight: .bold))
                        Text("AI")
                            .font(.system(size: 10, weight: .heavy))
                    }
                    .padding(.horizontal, Space.sm)
                    .padding(.vertical, Space.xs)
                    .background(
                        RoundedRectangle(cornerRadius: 2)
                            .fill(model.showAICoPilot ? StudioSurface.colliderMagenta : StudioSurface.tileDark)
                    )
                    .foregroundStyle(model.showAICoPilot ? Color.white : StudioSurface.colliderMagenta)
                }
                .buttonStyle(.plain)
                .help("Toggle Integrated AI Live-Act Co-Pilot (Command-K)")
            }
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.xs)
        .background(StudioSurface.cardHeader)
        .overlay(alignment: .bottom) {
            Rectangle().fill(StudioSurface.hairline).frame(height: 1)
        }
    }

    private func rigColor(_ rig: RigMode) -> Color {
        switch rig {
        case .rytm: StudioSurface.colliderEmerald
        case .analogFour: StudioSurface.colliderBlue
        case .dual: StudioSurface.colliderMagenta
        }
    }

    private var kitLibraryPopover: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack {
                Text("Kit Library (\(kitDocs.count))")
                    .font(.headline)
                Spacer()
                Button("New") { model.createNewKit() }.controlSize(.small)
                Button("Import…") { FilePanels.openImportPanel(into: model) }.controlSize(.small)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(kitDocs) { doc in
                        Button {
                            model.loadKitDocument(doc)
                            showKitPopover = false
                        } label: {
                            HStack {
                                Text(doc.title).font(.caption.weight(.semibold)).lineLimit(1)
                                Spacer()
                                Text(doc.summary).font(.system(size: 9).monospaced()).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .padding(.horizontal, Space.sm)
                            .padding(.vertical, Space.xs)
                            .background(model.selectedKitDocID == doc.id ? StudioSurface.colliderEmerald.opacity(0.22) : Color.clear, in: RoundedRectangle(cornerRadius: 2))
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

// MARK: - Iconic Collider K1..K12 Snapshot & Pink-to-Cyan Morph Strip

struct ColliderSnapshotStrip: View {
    @Environment(AppModel.self) private var model
    var usePatternSnapshots: Bool = false

    var body: some View {
        HStack(spacing: 2) {
            // Pink-to-Cyan horizontal Morph ribbon (from 01_kit.png!)
            GeometryReader { geo in
                let w = max(24, geo.size.width)
                ZStack {
                    LinearGradient(
                        colors: [StudioSurface.colliderCrimson, StudioSurface.colliderCyan],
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
                        .font(.caption2.monospacedDigit().weight(.heavy))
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
                            model.statusMessage = "Saved Pattern P\(idx + 1)"
                        } else if let p = model.patternSnapshots[idx] {
                            model.pushUndoSnapshot()
                            model.livePattern = p
                            model.statusMessage = "Loaded Pattern P\(idx + 1)"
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
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(isPrimary ? Color.black : (occupied ? StudioSurface.colliderSandGold : .secondary))
                        .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 2)
                                .fill(isPrimary ? StudioSurface.colliderSandGold : StudioSurface.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 2)
                                .strokeBorder(occupied ? StudioSurface.colliderSandGold.opacity(0.55) : StudioSurface.hairline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .help("\(prefix)\(idx + 1) — Click to recall, Option-click to store current \(usePatternSnapshots ? "Pattern" : "Kit")")
            }

            Button("UNDO") { model.undo() }
                .font(.caption2.weight(.heavy))
                .foregroundStyle(model.canUndo ? StudioSurface.colliderSandGold : .secondary.opacity(0.4))
                .frame(width: 48, height: 28)
                .buttonStyle(.plain)
                .disabled(!model.canUndo)

            Button("REDO") { model.redo() }
                .font(.caption2.weight(.heavy))
                .foregroundStyle(model.canRedo ? StudioSurface.colliderSandGold : .secondary.opacity(0.4))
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
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(StudioSurface.colliderMagenta)
                Spacer()
                Picker("Backend", selection: Binding(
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

            TextField("Model (\(ai.provider.defaultModel))", text: $ai.modelName)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .font(.caption.monospaced())

            if ai.provider != .ollama {
                SecureField("API Key (optional — Offline-Engine aktiv)", text: $ai.apiKey)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .font(.caption)
            }

            // Instant Live-Act Macro Chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Space.xs) {
                    ForEach(quickPrompts, id: \.0) { chip in
                        Button(chip.0) {
                            ai.sendPrompt(chip.1, model: model)
                        }
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, Space.sm)
                        .padding(.vertical, Space.xs)
                        .background(StudioSurface.colliderMagenta.opacity(0.22), in: RoundedRectangle(cornerRadius: Radius.xs))
                        .overlay(RoundedRectangle(cornerRadius: Radius.xs).strokeBorder(StudioSurface.colliderMagenta.opacity(0.5), lineWidth: 1))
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
                            Text(turn.role == .user ? "YOU" : "CONDUCTOR")
                                .font(.system(size: 9, weight: .heavy))
                                .foregroundStyle(turn.role == .user ? StudioSurface.colliderCyan : StudioSurface.colliderMagenta)

                            Text(turn.text)
                                .font(.caption)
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
                        .foregroundStyle(StudioSurface.colliderMagenta)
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
                        .font(.system(size: 9, weight: .bold).monospaced())
                        .padding(.horizontal, Space.xs)
                        .padding(.vertical, 2)
                        .background(StudioSurface.colliderEmerald.opacity(0.22), in: RoundedRectangle(cornerRadius: 2))
                        .foregroundStyle(StudioSurface.colliderEmerald)
                }
            }
        }
    }
}
