import AppKit
import SwiftUI
import PulsrackKit

// MARK: - SCREEN 5: Scene and Performance entry lists with assignment tables

struct ScenesWorkspaceView: View {
    var body: some View {
        VStack(spacing: Space.xs) {
            SnapshotStrip(usePatternSnapshots: false)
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
    private var tint: Color { isScenes ? StudioSurface.amber : StudioSurface.violet }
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
            Text(isScenes ? "SCENES" : "PERFORMANCES").font(.studio.weight(.heavy)).foregroundStyle(tint)
            Spacer()
            Text("\(MacroTools.total(of: side, in: model.liveKit)) von \(MacroTools.maxEntries) Einträgen")
                .font(.studioSmall.monospacedDigit())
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
                StudioTile(label: "\(prefix)\(pad + 1)\(locked ? " •" : "")", tint: tint, isActive: selectedPad == pad || playing) {
                    if NSEvent.modifierFlags.contains(.option) {
                        model.toggleMacroPadLock(side, pad)
                    } else {
                        model.selectMacroPad(side, pad)
                    }
                }
                .help("Klick wählt, Option-Klick sperrt")
            }
        }
        .frame(height: 24)
    }

    private var depthBar: some View {
        @Bindable var model = model
        let pad = selectedPad
        return HStack(spacing: Space.sm) {
            Text("P\(pad + 1) Tiefe").font(.studioSmall.weight(.bold))
            Slider(
                value: Binding(
                    get: { Double(model.liveKit.performances[pad].depth) },
                    set: { model.liveKit.performances[pad].depth = Int($0.rounded()) }
                ),
                in: 0...127
            )
            .controlSize(.small)
            Text("\(model.liveKit.performances[pad].depth)").font(.studioSmall.monospacedDigit()).frame(width: 28, alignment: .trailing)
            Button("Alle auf 0") {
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
                    isScenes ? "Keine Scene-Einträge" : "Keine Performance-Einträge",
                    systemImage: "square.stack.3d.up.slash",
                    description: Text("Erzeugen füllt alle offenen Pads. Hinzufügen setzt einen Eintrag auf \(prefix)\(selectedPad + 1).")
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
                    Text("(\(parameter.value))").foregroundStyle(StudioSurface.cyan)
                }
                Text(isScenes ? "\(parameter?.shown(fromRaw: row.entry.value) ?? row.entry.value)"
                    : row.entry.value < 0 ? "\(row.entry.value)" : "+\(row.entry.value)")
                    .foregroundStyle(StudioSurface.red)
                Spacer()
                if row.entry.isLocked { Image(systemName: "lock.fill").foregroundStyle(StudioSurface.lockGold) }
            }
            .font(.studio.monospacedDigit())
            .padding(.horizontal, Space.sm)
            .frame(height: 24)
            .background(selectedID == row.id ? tint.opacity(0.24) : StudioSurface.tileDark)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(row.entry.isLocked ? "Eintrag entsperren" : "Eintrag sperren") { model.toggleMacroEntryLock(side, row.pad, row.id) }
            Button("Eintrag löschen", role: .destructive) { model.replaceKit(MacroTools.remove(row.id, from: side, pad: row.pad, in: model.liveKit), "Eintrag löschen") }
        }
    }

    /// Synth parameter names already start with the machine code.
    private func title(_ machine: String, _ name: String) -> String {
        name.hasPrefix(machine) ? name : "\(machine) \(name)"
    }

    private var actions: some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) {
                StudioTile(label: "Erzeugen", tint: StudioSurface.amber, filled: true) {
                    if isScenes { model.randomizeScenes() } else { model.randomizePerformances() }
                }
                StudioTile(label: "Würfeln", tint: StudioSurface.red, filled: true) { run(.randomize, "Würfeln") }
                StudioTile(label: "Morph", tint: StudioSurface.blue, filled: true) { run(.morph, "Morph") }
                if isScenes {
                    StudioTile(label: "S\(selectedPad + 1) übernehmen", tint: StudioSurface.green, filled: true) {
                        model.replaceKit(MacroTools.commitScene(selectedPad, in: model.liveKit), "Scene \(selectedPad + 1) übernehmen")
                    }
                } else {
                    StudioTile(label: "Umkehren", tint: StudioSurface.green, filled: true) { run(.invert, "Umkehren") }
                    StudioTile(label: "Übernehmen", tint: StudioSurface.green, filled: true) { model.commitPerformancesToKit() }
                }
                StudioTile(label: "Leeren", tint: StudioSurface.clay, filled: true) { run(.clear, "Leeren") }
            }
            HStack(spacing: 2) {
                StudioTile(label: "Weniger") { run(.less, "Weniger") }
                StudioTile(label: "Mehr") { run(.more, "Mehr") }
                StudioTile(label: "Stauchen", tint: StudioSurface.red) { run(.collapse, "Stauchen") }
                StudioTile(label: "Kopieren") {
                    model.macroClipboard = MacroTools.entries(of: side, pad: selectedPad, in: model.liveKit)
                    model.statusMessage = "\(model.macroClipboard.count) Einträge von \(prefix)\(selectedPad + 1) kopiert"
                }
                StudioTile(label: "Einsetzen") {
                    model.replaceKit(MacroTools.paste(model.macroClipboard, to: side, pad: selectedPad, in: model.liveKit), "In \(prefix)\(selectedPad + 1) einsetzen")
                }
                .disabled(model.macroClipboard.isEmpty)
                .opacity(model.macroClipboard.isEmpty ? 0.4 : 1)
                StudioTile(label: padLocked ? "\(prefix)\(selectedPad + 1) entsperren" : "\(prefix)\(selectedPad + 1) sperren", tint: StudioSurface.lockGold, isActive: padLocked) {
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
                StudioTile(label: "Neu") {
                    model.replaceKit(MacroTools.add(1, to: side, pad: selectedPad, track: model.selectedTrackNumber - 1, in: model.liveKit), "Eintrag hinzufügen")
                }
                StudioTile(label: "Weg", tint: StudioSurface.clay) {
                    if let row = selectedRow { model.replaceKit(MacroTools.remove(row.id, from: side, pad: row.pad, in: model.liveKit), "Eintrag löschen") }
                }
                StudioTile(label: "Rnd", tint: StudioSurface.red) {
                    change("Zufallsziel") { $0.destinationCode = MacroTools.randomDestination().rawValue }
                }
                StudioTile(label: "Weniger") { change("Weniger") { $0.value -= 8 } }
                StudioTile(label: "Mehr") { change("Mehr") { $0.value += 8 } }
            }
            .frame(width: 48)

            VStack(spacing: 2) {
                if let row = selectedRow {
                    editor(row)
                } else {
                    Text("Wähle einen Eintrag, um Pad, Spur, Ziel und Wert zu ändern.")
                        .font(.studio)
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
                ForEach(0..<12, id: \.self) { Text("Spur \($0 + 1)").tag($0) }
            }
            Picker("Ziel", selection: Binding(get: { row.entry.destination }, set: { v in change("Ziel") { $0.destinationCode = v.rawValue } })) {
                ForEach(RytmDestination.allCases.filter { $0 != .none }) { Text($0.label).tag($0) }
            }
            Stepper("Wert \(row.entry.value)", value: Binding(get: { row.entry.value }, set: { v in change("Wert") { $0.value = v } }), in: side.valueRange)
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
            model.statusMessage = "Wähle zuerst einen Eintrag"
            return
        }
        model.replaceKit(MacroTools.change(row.id, in: side, pad: row.pad, kit: model.liveKit, body), name)
    }
}
