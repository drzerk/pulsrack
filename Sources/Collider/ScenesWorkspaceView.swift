import AppKit
import SwiftUI
import ColliderKit

// MARK: - SCREEN 5: Scene and Performance entry lists with assignment tables

struct ScenesWorkspaceView: View {
    var body: some View {
        VStack(spacing: Space.xs) {
            ColliderSnapshotStrip(usePatternSnapshots: false)
                .frame(maxWidth: .infinity)
                .gridProbe("scn-snaps", area: "scn-page")
            HStack(spacing: Space.sm) {
                MacroColumn(side: .scenes)
                MacroColumn(side: .performances)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("scn-split-lists", area: "scn-page")
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("scn-page", inset: Space.sm)
    }
}

private struct MacroRow: Identifiable {
    var pad: Int
    var entry: RytmMacroEntry
    var id: UUID { entry.id }
}

private struct MacroColumn: View {
    @Environment(AppModel.self) private var model
    var side: MacroSide

    private var isScenes: Bool { side == .scenes }
    private var tint: Color { isScenes ? StudioSurface.colliderSandGold : StudioSurface.colliderMagenta }
    private var prefix: String { isScenes ? "S" : "P" }
    private var selectedPad: Int { isScenes ? model.selectedScenePadIndex : model.selectedPerfPadIndex }
    private var selectedID: UUID? { isScenes ? model.selectedSceneEntry : model.selectedPerfEntry }
    private var selectedRow: MacroRow? { rows.first { $0.id == selectedID } }
    private var padLocked: Bool { isScenes ? model.liveKit.scenes[selectedPad].isLocked : model.liveKit.performances[selectedPad].isLocked }
    private var rows: [MacroRow] {
        (0..<12).flatMap { pad in MacroTools.entries(of: side, pad: pad, in: model.liveKit).map { MacroRow(pad: pad, entry: $0) } }
    }

    var body: some View {
        VStack(spacing: Space.xs) {
            header
            padStrip
            if !isScenes { depthBar }
            entryList
            actions
            assignments
        }
        .padding(Space.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.card)
        .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))
    }

    private var header: some View {
        HStack {
            Text(isScenes ? "SCENES" : "PERFORMANCES").font(.caption.weight(.heavy)).foregroundStyle(tint)
            Spacer()
            Text("\(MacroTools.total(of: side, in: model.liveKit)) of \(MacroTools.maxEntries) entries")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, Space.sm)
        .frame(height: 24)
        .background(tint.opacity(0.22))
    }

    private var padStrip: some View {
        HStack(spacing: 2) {
            ForEach(0..<12, id: \.self) { pad in
                let locked = isScenes ? model.liveKit.scenes[pad].isLocked : model.liveKit.performances[pad].isLocked
                let playing = isScenes && model.liveKit.activeSceneIndex == pad
                ColliderActionTile(label: "\(prefix)\(pad + 1)\(locked ? " •" : "")", tint: tint, isActive: selectedPad == pad || playing) {
                    if NSEvent.modifierFlags.contains(.option) {
                        model.toggleMacroPadLock(side, pad)
                    } else {
                        model.selectMacroPad(side, pad)
                    }
                }
                .help("Click to select, Option-click to lock")
            }
        }
        .frame(height: 24)
    }

    private var depthBar: some View {
        @Bindable var model = model
        let pad = selectedPad
        return HStack(spacing: Space.sm) {
            Text("P\(pad + 1) Depth").font(.caption2.weight(.bold))
            Slider(
                value: Binding(
                    get: { Double(model.liveKit.performances[pad].depth) },
                    set: { model.liveKit.performances[pad].depth = Int($0.rounded()) }
                ),
                in: 0...127
            )
            .controlSize(.small)
            Text("\(model.liveKit.performances[pad].depth)").font(.caption2.monospacedDigit()).frame(width: 28, alignment: .trailing)
            Button("Zero All") {
                for i in model.liveKit.performances.indices { model.liveKit.performances[i].depth = 0 }
            }
            .controlSize(.small)
        }
        .padding(.horizontal, Space.sm)
        .frame(height: 24)
    }

    private var entryList: some View {
        Group {
            if rows.isEmpty {
                ContentUnavailableView(
                    isScenes ? "No Scene Entries" : "No Performance Entries",
                    systemImage: "square.stack.3d.up.slash",
                    description: Text("Create fills all unlocked pads. Add puts one entry on \(prefix)\(selectedPad + 1).")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(rows) { entryRow($0) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func entryRow(_ row: MacroRow) -> some View {
        let parameter = MacroTools.target(of: row.entry, in: model.liveKit)
        let machine = row.entry.isAssigned ? model.liveKit.tracks[row.entry.trackIndex].machine.shortCode : ""
        return Button {
            model.selectMacroEntry(side, row.pad, row.id)
        } label: {
            HStack(spacing: Space.sm) {
                Text("\(prefix)\(row.pad + 1):").fontWeight(.heavy).foregroundStyle(tint).frame(width: 32, alignment: .leading)
                Text("\(row.entry.trackIndex + 1) - \(title(machine, parameter?.name ?? row.entry.destination.label))").lineLimit(1)
                if let parameter {
                    Text("(\(parameter.value))").foregroundStyle(StudioSurface.colliderCyan)
                }
                Text(isScenes ? "\(parameter?.shown(fromRaw: row.entry.value) ?? row.entry.value)"
                    : row.entry.value < 0 ? "\(row.entry.value)" : "+\(row.entry.value)")
                    .foregroundStyle(StudioSurface.colliderCrimson)
                Spacer()
                if row.entry.isLocked { Image(systemName: "lock.fill").foregroundStyle(StudioSurface.lockGold) }
            }
            .font(.caption.monospacedDigit())
            .padding(.horizontal, Space.sm)
            .frame(height: 24)
            .background(selectedID == row.id ? tint.opacity(0.24) : StudioSurface.tileDark)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(row.entry.isLocked ? "Unlock Entry" : "Lock Entry") { model.toggleMacroEntryLock(side, row.pad, row.id) }
            Button("Delete Entry", role: .destructive) { model.replaceKit(MacroTools.remove(row.id, from: side, pad: row.pad, in: model.liveKit), "Delete Entry") }
        }
    }

    /// Synth parameter names already start with the machine code.
    private func title(_ machine: String, _ name: String) -> String {
        name.hasPrefix(machine) ? name : "\(machine) \(name)"
    }

    private var actions: some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) {
                ColliderActionTile(label: "Create", tint: StudioSurface.colliderSandGold, filled: true) {
                    if isScenes { model.randomizeScenes() } else { model.randomizePerformances() }
                }
                ColliderActionTile(label: "Randomize", tint: StudioSurface.colliderCrimson, filled: true) { run(.randomize, "Randomize") }
                ColliderActionTile(label: "Morph", tint: StudioSurface.colliderBlue, filled: true) { run(.morph, "Morph") }
                if isScenes {
                    ColliderActionTile(label: "Commit S\(selectedPad + 1)", tint: StudioSurface.colliderEmerald, filled: true) {
                        model.replaceKit(MacroTools.commitScene(selectedPad, in: model.liveKit), "Commit Scene \(selectedPad + 1)")
                    }
                } else {
                    ColliderActionTile(label: "Invert", tint: StudioSurface.colliderEmerald, filled: true) { run(.invert, "Invert") }
                    ColliderActionTile(label: "Commit", tint: StudioSurface.colliderEmerald, filled: true) { model.commitPerformancesToKit() }
                }
                ColliderActionTile(label: "Clear", tint: StudioSurface.colliderUmber, filled: true) { run(.clear, "Clear") }
            }
            HStack(spacing: 2) {
                ColliderActionTile(label: "Less") { run(.less, "Less") }
                ColliderActionTile(label: "More") { run(.more, "More") }
                ColliderActionTile(label: "Collapse", tint: StudioSurface.colliderCrimson) { run(.collapse, "Collapse") }
                ColliderActionTile(label: "COPY") {
                    model.macroClipboard = MacroTools.entries(of: side, pad: selectedPad, in: model.liveKit)
                    model.statusMessage = "Copied \(model.macroClipboard.count) entries from \(prefix)\(selectedPad + 1)"
                }
                ColliderActionTile(label: "PASTE") {
                    model.replaceKit(MacroTools.paste(model.macroClipboard, to: side, pad: selectedPad, in: model.liveKit), "Paste to \(prefix)\(selectedPad + 1)")
                }
                .disabled(model.macroClipboard.isEmpty)
                .opacity(model.macroClipboard.isEmpty ? 0.4 : 1)
                ColliderActionTile(label: padLocked ? "Unlock \(prefix)\(selectedPad + 1)" : "Lock \(prefix)\(selectedPad + 1)", tint: StudioSurface.lockGold, isActive: padLocked) {
                    model.toggleMacroPadLock(side, selectedPad)
                }
            }
        }
        .frame(height: 56)
    }

    /// Add, delete and retarget single entries.
    private var assignments: some View {
        HStack(alignment: .top, spacing: Space.xs) {
            VStack(spacing: 2) {
                ColliderActionTile(label: "Add") {
                    model.replaceKit(MacroTools.add(1, to: side, pad: selectedPad, track: model.selectedTrackNumber - 1, in: model.liveKit), "Add Entry")
                }
                ColliderActionTile(label: "Del", tint: StudioSurface.colliderUmber) {
                    if let row = selectedRow { model.replaceKit(MacroTools.remove(row.id, from: side, pad: row.pad, in: model.liveKit), "Delete Entry") }
                }
                ColliderActionTile(label: "Rnd", tint: StudioSurface.colliderCrimson) {
                    change("Random Target") { $0.destinationCode = MacroTools.randomDestination().rawValue }
                }
                ColliderActionTile(label: "Less") { change("Less") { $0.value -= 8 } }
                ColliderActionTile(label: "More") { change("More") { $0.value += 8 } }
            }
            .frame(width: 48)

            VStack(spacing: 2) {
                if let row = selectedRow {
                    editor(row)
                } else {
                    Text("Select an entry to change its pad, Track, target and value.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StudioSurface.tileDark)
        }
        .frame(height: 144)
    }

    private func editor(_ row: MacroRow) -> some View {
        Form {
            Picker("Pad", selection: Binding(get: { row.pad }, set: { model.moveMacroEntry(side, row.entry, from: row.pad, to: $0) })) {
                ForEach(0..<12, id: \.self) { Text("\(isScenes ? "Scene" : "Perf") \($0 + 1)").tag($0) }
            }
            Picker("Track", selection: Binding(get: { row.entry.trackIndex }, set: { v in change("Track") { $0.trackIndex = v } })) {
                ForEach(0..<12, id: \.self) { Text("Track \($0 + 1)").tag($0) }
            }
            Picker("Target", selection: Binding(get: { row.entry.destination }, set: { v in change("Target") { $0.destinationCode = v.rawValue } })) {
                ForEach(RytmDestination.allCases.filter { $0 != .none }) { Text($0.label).tag($0) }
            }
            Stepper("Value \(row.entry.value)", value: Binding(get: { row.entry.value }, set: { v in change("Value") { $0.value = v } }), in: side.valueRange)
        }
        .controlSize(.small)
        .padding(Space.sm)
        .disabled(row.entry.isLocked)
    }

    private func run(_ edit: MacroEdit, _ name: String) {
        model.replaceKit(MacroTools.apply(edit, to: side, in: model.liveKit), "\(name) \(isScenes ? "Scenes" : "Performances")")
    }

    private func change(_ name: String, _ body: (inout RytmMacroEntry) -> Void) {
        guard let row = selectedRow else {
            model.statusMessage = "Select an entry first"
            return
        }
        model.replaceKit(MacroTools.change(row.id, in: side, pad: row.pad, kit: model.liveKit, body), name)
    }
}
