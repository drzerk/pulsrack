import AppKit
import SwiftUI
import ColliderKit

// MARK: - Analog Four: four Track columns, page and generator matrix, snapshots and a lower panel

struct A4WorkspaceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Space.xs) {
            HStack(spacing: Space.xs) {
                modeRail
                trackColumns
                A4ActionMatrix()
                scopeRail
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("a4-top", area: "a4-page")
            snapshotStrip
                .gridProbe("a4-snaps", area: "a4-page")
            A4LowerPanel()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .gridProbe("a4-panel", area: "a4-page")
            footer
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("a4-page", inset: Space.sm)
    }

    private var modeRail: some View {
        VStack(spacing: 2) {
            ForEach(A4PadMode.allCases) { mode in
                ColliderActionTile(label: mode.rawValue, isActive: model.a4PadMode == mode) { model.a4PadMode = mode }
            }
        }
        .frame(width: 48)
    }

    private var trackColumns: some View {
        HStack(spacing: Space.xs) {
            ForEach(0..<4, id: \.self) { A4TrackColumn(index: $0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var scopeRail: some View {
        VStack(spacing: 2) {
            ColliderActionTile(label: "Rand", tint: StudioSurface.colliderCrimson) { model.generateA4Kit() }
            ColliderActionTile(label: "Morph", tint: StudioSurface.colliderCyan) { model.morphA4(to: 0.5) }
            ColliderActionTile(label: "Reset", tint: StudioSurface.colliderSandGold) { model.runA4Tool(.reset) }
            ColliderActionTile(label: "All", isActive: model.a4AllTracks) { model.a4AllTracks.toggle() }
        }
        .frame(width: 48)
    }

    private var snapshotStrip: some View {
        HStack(spacing: 2) {
            ForEach(0..<12, id: \.self) { slot in
                ColliderActionTile(
                    label: "K\(slot + 1)",
                    tint: model.a4Snapshots[slot] == nil ? StudioSurface.tileDark : StudioSurface.colliderSandGold,
                    isActive: model.a4SnapshotSlot == slot,
                    filled: model.a4SnapshotSlot == slot
                ) {
                    if NSEvent.modifierFlags.contains(.option) { model.captureA4Snapshot(slot) } else { model.recallA4Snapshot(slot) }
                }
                .help("Click to recall (an empty slot stores), Option-click to store")
            }
            Slider(value: Binding(get: { model.a4Morph }, set: { model.morphA4(to: $0) }), in: 0...1)
                .frame(width: 168)
                .padding(.horizontal, Space.sm)
                .accessibilityLabel("Snapshot morph")
        }
        .frame(height: 28)
    }

    private var footer: some View {
        HStack(spacing: Space.lg) {
            ForEach(A4Panel.allCases) { panel in
                let on = model.a4Panel == panel
                Button { model.a4Panel = panel } label: {
                    VStack(spacing: 2) {
                        Text(panel.rawValue)
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(on ? StudioSurface.colliderSandGold : .secondary)
                        Rectangle().fill(on ? StudioSurface.colliderSandGold : Color.clear).frame(width: 28, height: 2)
                    }
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text(model.statusMessage).font(.system(size: 10).monospaced()).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(height: 20)
    }
}

private struct A4TrackColumn: View {
    @Environment(AppModel.self) private var model
    var index: Int

    private static let waves = ["SAW", "TRP", "PLS", "TRI", "IN L", "IN R", "FDB", "OFF"]
    private static let toggles: [(String, String, Int)] = [
        ("OVR", "f.ovr", 40), ("FLT1", "f1.frq", 64), ("FLT2", "f2.frq", 64),
        ("CHR", "amp.cho", 64), ("DEL", "amp.del", 64), ("REV", "amp.rev", 64),
    ]

    private var voice: A4VoiceTrack { model.liveA4Kit.tracks[index] }

    var body: some View {
        VStack(spacing: 2) {
            ColliderGlowPad(
                title: "T\(index + 1)",
                subtitle: voice.name,
                glowColor: StudioSurface.colliderSandGold,
                isSelected: model.selectedA4TrackNumber == index + 1,
                isLocked: voice.isLocked,
                isMuted: voice.isMuted
            ) { press() }
            .frame(height: 112)

            A4Bar(label: "PAN", value: voice.value("amp.pan"), range: -64...63, tint: StudioSurface.colliderSandGold) { v in
                model.changeA4 { $0.tracks[index].set("amp.pan", v) }
            }
            .frame(height: 24)

            ForEach(["osc1.wav", "osc2.wav"], id: \.self) { id in
                Menu(Self.waves[min(voice.value(id), 7)]) {
                    ForEach(0..<8, id: \.self) { wave in
                        Button(Self.waves[wave]) { model.changeA4 { $0.tracks[index].set(id, wave) } }
                    }
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .font(.caption2.weight(.bold))
                .frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24)
                .background(StudioSurface.tileDark)
                .help(id == "osc1.wav" ? "Oscillator 1 waveform" : "Oscillator 2 waveform")
            }

            HStack(spacing: 2) {
                A4Fader(value: voice.level, label: "Track \(index + 1) level") { v in
                    model.changeA4 { if !$0.tracks[index].isLocked { $0.tracks[index].level = v } }
                }
                VStack(spacing: 2) {
                    ForEach(Self.toggles, id: \.0) { title, id, on in
                        let active = voice.value(id) != (A4Map.parameter(id)?.standard ?? 0)
                        ColliderActionTile(label: title, tint: StudioSurface.colliderMagenta, isActive: active) {
                            let standard = A4Map.parameter(id)?.standard ?? 0
                            model.changeA4 { $0.tracks[index].set(id, active ? standard : on) }
                        }
                        .help("Switch between the standard value and \(on)")
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity)
    }

    private func press() {
        switch model.a4PadMode {
        case .track:
            model.selectedA4TrackNumber = index + 1
            model.playA4Key(note: 48 + model.musicalRoot.rawValue, track: index)
        case .mute:
            model.changeA4 { $0.tracks[index].isMuted.toggle() }
        case .lock:
            model.liveA4Kit.tracks[index].isLocked.toggle()
        }
    }
}

/// Page tiles, sound recipes, tools and the coloured action row.
private struct A4ActionMatrix: View {
    @Environment(AppModel.self) private var model

    private static let toolRows: [[A4Tool]] = [
        [.normalize, .volumeArp, .randomMotion, .pitchDrift, .mono],
        [.fxUp, .fxDown, .octaveUp, .octaveDown, .noSubs],
        [.slowEnvelope, .fastEnvelope, .envelopeUp, .envelopeDown, .filterEnvelope, .filterSweep],
        [.panLFO, .filterLFO, .depthUp, .depthDown, .randomDestination],
    ]

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) {
                section(.osc1); section(.osc2); section(.filter); section(.chorus); section(.delay)
                ColliderActionTile(label: "TRK", tint: StudioSurface.colliderSandGold, isActive: !model.a4AllTracks) { model.a4AllTracks.toggle() }
            }
            HStack(spacing: 2) {
                section(.amp); section(.envelopes); section(.lfo); section(.reverb)
                panel("MODS", .mods, StudioSurface.colliderMagenta)
                panel("MIXER", .mixer, StudioSurface.colliderSandGold)
            }
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 2) {
                    ForEach(Array(A4Recipe.allCases[(row * 5)..<(row * 5 + 5)])) { recipe in
                        ColliderActionTile(label: recipe.rawValue) { model.runA4Recipe(recipe) }
                    }
                }
            }
            ForEach(0..<Self.toolRows.count, id: \.self) { row in
                HStack(spacing: 2) {
                    ForEach(Self.toolRows[row]) { tool in
                        ColliderActionTile(label: tool.rawValue, tint: tool == .fxUp || tool == .fxDown ? StudioSurface.colliderCyan : StudioSurface.tileDark) {
                            model.runA4Tool(tool)
                        }
                    }
                }
            }
            HStack(spacing: 2) {
                ColliderActionTile(label: "COPY", tint: StudioSurface.colliderMagenta, filled: true) {
                    model.a4Clipboard = model.liveA4Kit.tracks[model.a4TrackIndex]
                    model.statusMessage = "Copied T\(model.a4TrackIndex + 1)"
                }
                ColliderActionTile(label: "PASTE") { model.pasteA4Track() }
                    .disabled(model.a4Clipboard == nil)
                    .opacity(model.a4Clipboard == nil ? 0.4 : 1)
                ColliderActionTile(label: "SPREAD", tint: StudioSurface.colliderBlue, filled: true) {
                    model.replaceA4(A4Tools.spread(model.liveA4Kit), "Spread")
                }
                ColliderActionTile(label: "FILL SNAPS", tint: StudioSurface.colliderSandGold, filled: true) { model.fillA4Snapshots() }
                ColliderActionTile(label: "KIT GEN", tint: StudioSurface.colliderUmber, filled: true) { model.generateA4Kit() }
                ColliderActionTile(label: "PTN ARP", tint: StudioSurface.colliderCrimson, filled: true) { model.arpeggiateA4Pattern() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func section(_ section: A4Section) -> some View {
        ColliderActionTile(
            label: section.rawValue,
            tint: section.isEffect ? StudioSurface.colliderBlue : StudioSurface.colliderSlate,
            isActive: model.a4Panel == .parameters && model.a4Section == section
        ) {
            model.a4Section = section
            model.a4Panel = .parameters
        }
    }

    private func panel(_ title: String, _ panel: A4Panel, _ tint: Color) -> some View {
        ColliderActionTile(label: title, tint: tint, isActive: model.a4Panel == panel) { model.a4Panel = panel }
    }
}

private struct A4LowerPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            switch model.a4Panel {
            case .parameters: parameters
            case .keys: A4Keyboard()
            case .mods: mods
            case .mixer: mixer
            case .banks: banks
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.card)
    }

    // MARK: Parameter bars

    private var parameters: some View {
        let section = model.a4Section
        let track = section.isEffect ? A4Map.fxTrack : model.a4TrackIndex
        let voice = model.liveA4Kit.tracks[track]
        return HStack(spacing: Space.sm) {
            VStack(spacing: 2) {
                ForEach(A4Section.allCases) { s in
                    ColliderActionTile(label: s.rawValue, isActive: s == section) { model.a4Section = s }
                }
            }
            .frame(width: 56)
            VStack(alignment: .leading, spacing: Space.sm) {
                ForEach(section.pageIDs, id: \.self) { pageID in
                    if let page = A4Map.page(pageID) {
                        Text("\(section.isEffect ? "FX" : "T\(track + 1)") · \(page.title)")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.sm), count: 5), spacing: Space.sm) {
                            ForEach(page.parameters) { p in bar(p, voice: voice, track: track) }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Space.sm)
            VStack(spacing: 2) {
                ColliderActionTile(label: "ALL", isActive: model.a4AllTracks) { model.a4AllTracks.toggle() }
                ColliderActionTile(label: "LOCK", tint: StudioSurface.colliderCrimson, isActive: model.a4LockBars) { model.a4LockBars.toggle() }
                    .help("Click a bar to lock or unlock it")
                ColliderActionTile(label: "UNLOCK", tint: StudioSurface.colliderUmber) {
                    model.liveA4Kit.tracks[track].lockedParameters = []
                    model.liveA4Kit.tracks[track].isLocked = false
                }
            }
            .frame(width: 64)
        }
        .padding(.horizontal, Space.sm)
    }

    private func bar(_ p: A4Parameter, voice: A4VoiceTrack, track: Int) -> some View {
        let locked = voice.isLocked || voice.lockedParameters.contains(p.id)
        return A4Bar(label: p.short, value: voice.value(p.id), range: p.range, tint: locked ? StudioSurface.lockGold : StudioSurface.colliderSlate) { v in
            guard !model.a4LockBars else { return }
            model.changeA4 { kit in
                let targets = track == A4Map.fxTrack ? [track] : (model.a4AllTracks ? [0, 1, 2, 3] : [track])
                let delta = v - kit.tracks[track].value(p.id)
                for i in targets { kit.tracks[i].set(p.id, i == track ? v : kit.tracks[i].value(p.id) + delta) }
            }
        }
        .overlay {
            if model.a4LockBars {
                Button {
                    if !model.liveA4Kit.tracks[track].lockedParameters.insert(p.id).inserted {
                        model.liveA4Kit.tracks[track].lockedParameters.remove(p.id)
                    }
                } label: {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Lock \(p.name)")
            }
        }
        .frame(height: 32)
        .help(p.name)
    }

    // MARK: Modulation routes

    private var mods: some View {
        @Bindable var model = model
        let source = model.a4ModSource
        let track = model.a4TrackIndex
        let routes = model.liveA4Kit.tracks[track].routes(source)
        let targets = A4Map.synthPages.flatMap(\.parameters)

        func change(_ slot: Int, _ body: (inout A4ModRoute) -> Void) {
            guard !model.liveA4Kit.tracks[track].isLocked else { return }
            var next = routes
            body(&next[slot])
            model.liveA4Kit.tracks[track].modulation[source.rawValue] = next
        }

        return HStack(spacing: Space.sm) {
            VStack(spacing: 2) {
                ForEach(A4ModSource.allCases) { s in
                    ColliderActionTile(label: s.rawValue, tint: StudioSurface.colliderMagenta, isActive: s == source) { model.a4ModSource = s }
                }
            }
            .frame(width: 112)
            VStack(spacing: Space.sm) {
                Text("T\(track + 1) · \(source.rawValue) · kept in the app, not sent to the device")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: Space.sm) {
                    ForEach(0..<A4ModSource.slots, id: \.self) { slot in
                        VStack(spacing: Space.sm) {
                            Picker("Destination \(slot + 1)", selection: Binding(get: { routes[slot].destination }, set: { v in change(slot) { $0.destination = v } })) {
                                Text("Unused").tag("")
                                ForEach(targets) { Text($0.name).tag($0.id) }
                            }
                            .labelsHidden()
                            A4Bar(label: "DEPTH", value: routes[slot].depth, range: -128...127, tint: StudioSurface.colliderMagenta) { v in
                                change(slot) { $0.depth = v }
                            }
                            .frame(height: 48)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, Space.sm)
            VStack(spacing: 2) {
                ColliderActionTile(label: "Reset") { model.liveA4Kit.tracks[track].modulation[source.rawValue] = nil }
                ColliderActionTile(label: "Rand Dest", tint: StudioSurface.colliderCrimson) { model.runA4Tool(.randomDestination) }
                ColliderActionTile(label: "Less Depth") { for s in 0..<A4ModSource.slots { change(s) { $0.depth = $0.depth * 3 / 4 } } }
                ColliderActionTile(label: "More Depth") { for s in 0..<A4ModSource.slots { change(s) { $0.depth = min(max($0.depth * 5 / 4, -128), 127) } } }
                ColliderActionTile(label: "Invert") { for s in 0..<A4ModSource.slots { change(s) { $0.depth = min(-$0.depth, 127) } } }
            }
            .frame(width: 96)
        }
        .padding(.horizontal, Space.sm)
    }

    // MARK: Mixer

    private var mixer: some View {
        HStack(spacing: Space.sm) {
            ForEach(0..<4, id: \.self) { i in
                let voice = model.liveA4Kit.tracks[i]
                VStack(spacing: Space.xs) {
                    Text("T\(i + 1) · \(voice.name)").font(.caption.weight(.heavy))
                    ForEach(["amp.vol", "amp.pan", "amp.cho", "amp.del", "amp.rev"], id: \.self) { id in
                        if let p = A4Map.parameter(id) {
                            A4Bar(label: p.name, value: voice.value(id), range: p.range, tint: StudioSurface.colliderBlue) { v in
                                model.changeA4 { $0.tracks[i].set(id, v) }
                            }
                            .frame(maxHeight: .infinity)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(Space.sm)
    }

    // MARK: Pattern and Kit slots of Project A

    private var banks: some View {
        HStack(spacing: Space.sm) {
            slots(title: "A4 PATTERNS", tint: StudioSurface.colliderMagenta, patternOnly: true)
            slots(title: "A4 KITS", tint: StudioSurface.colliderUmber, patternOnly: false)
            VStack(spacing: 2) {
                ColliderActionTile(label: "Random Song", tint: StudioSurface.colliderCrimson) { model.playRandomSlot() }
                    .help("Jump to another filled slot of Project A")
            }
            .frame(width: 112)
        }
        .padding(Space.sm)
    }

    private func slots(title: String, tint: Color, patternOnly: Bool) -> some View {
        let bank = patternOnly ? model.activeBankA : model.activeKitBank
        return VStack(spacing: 2) {
            Text(title).font(.caption2.weight(.heavy))
            HStack(spacing: 2) {
                ForEach(0..<8, id: \.self) { b in
                    ColliderActionTile(label: ["A", "B", "C", "D", "E", "F", "G", "H"][b], tint: tint, isActive: b == bank) {
                        if patternOnly { model.activeBankA = b } else { model.activeKitBank = b }
                    }
                }
            }
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 2) {
                    ForEach(0..<8, id: \.self) { column in
                        let slot = bank * 16 + row * 8 + column
                        let item = model.projectA.slots[slot]
                        let filled = patternOnly ? item.a4Pattern != nil : model.projectA.a4Kit(for: item) != nil
                        ColliderActionTile(label: "\(row * 8 + column + 1)", tint: filled ? tint : StudioSurface.tileDark) {
                            model.loadA4(fromSlot: slot, patternOnly: patternOnly)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Two and a half octaves. Where you drag on a key sets the chosen control.
private struct A4Keyboard: View {
    @Environment(AppModel.self) private var model

    private static let blackAfter: Set<Int> = [0, 2, 5, 7, 9]
    private static let whiteSteps = [0, 2, 4, 5, 7, 9, 11]

    var body: some View {
        @Bindable var model = model
        HStack(spacing: Space.sm) {
            VStack(alignment: .leading, spacing: Space.sm) {
                Text("\(model.musicalRoot.label) \(model.musicalScale.rawValue)")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(StudioSurface.colliderCrimson)
                Stepper("Oct \(model.a4Octave)", value: $model.a4Octave, in: 0...7)
                Stepper("Vel \(model.a4Velocity)", value: $model.a4Velocity, in: 1...127, step: 8)
                Toggle("Latch", isOn: $model.a4Latch)
                Picker("Track", selection: $model.selectedA4TrackNumber) {
                    ForEach(1...4, id: \.self) { Text("T\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .font(.caption.monospacedDigit())
            .controlSize(.small)
            .frame(width: 144)

            GeometryReader { geo in
                let whites = 22
                let width = geo.size.width / CGFloat(whites)
                ZStack(alignment: .topLeading) {
                    ForEach(0..<whites, id: \.self) { i in
                        key(semitone: i / 7 * 12 + Self.whiteSteps[i % 7], black: false)
                            .frame(width: max(0, width - 2), height: geo.size.height)
                            .offset(x: CGFloat(i) * width) // grid: ok key position
                    }
                    ForEach(0..<(whites - 1), id: \.self) { i in
                        let semitone = i / 7 * 12 + Self.whiteSteps[i % 7]
                        if Self.blackAfter.contains(semitone % 12) {
                            key(semitone: semitone + 1, black: true)
                                .frame(width: width * 0.6, height: geo.size.height * 0.6)
                                .offset(x: CGFloat(i + 1) * width - width * 0.3 - 1) // grid: ok black key straddles two white keys
                        }
                    }
                }
            }

            VStack(spacing: 2) {
                ForEach(A4KeyControl.allCases) { control in
                    ColliderActionTile(label: control.rawValue, tint: StudioSurface.colliderBlue, isActive: model.a4KeyControl == control) {
                        model.a4KeyControl = control
                    }
                }
            }
            .frame(width: 96)
        }
        .padding(Space.sm)
    }

    private func key(semitone: Int, black: Bool) -> some View {
        let note = (model.a4Octave + 1) * 12 + semitone
        let inScale = model.musicalScale.intervals.contains(((semitone - model.musicalRoot.rawValue) % 12 + 12) % 12)
        return GeometryReader { geo in
            RoundedRectangle(cornerRadius: 2)
                .fill(black ? StudioSurface.encoderWell : StudioSurface.colliderSlate.opacity(0.55))
                .overlay(alignment: .bottom) {
                    if inScale {
                        Circle().fill(StudioSurface.colliderSandGold).frame(width: 8, height: 8).padding(.bottom, Space.sm)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(StudioSurface.hairline, lineWidth: 1))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            if drag.translation == .zero { model.playA4Key(note: note, track: model.a4TrackIndex) }
                            let amount = 1 - min(max(drag.location.y / max(1, geo.size.height), 0), 1)
                            let track = model.a4TrackIndex
                            model.changeA4 { kit in
                                for id in model.a4KeyControl.targets {
                                    guard let p = A4Map.parameter(id) else { continue }
                                    let span = Double(p.range.upperBound - p.range.lowerBound)
                                    kit.tracks[track].set(id, p.range.lowerBound + Int((span * amount).rounded()))
                                }
                            }
                        }
                )
        }
        .accessibilityElement()
        .accessibilityLabel("Note \(note)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.playA4Key(note: note, track: model.a4TrackIndex) }
    }
}

/// A horizontal value bar: drag to set, filled from the left or, around zero, from the middle.
private struct A4Bar: View {
    var label: String
    var value: Int
    var range: ClosedRange<Int>
    var tint: Color
    var set: (Int) -> Void

    var body: some View {
        GeometryReader { geo in
            let span = CGFloat(max(1, range.upperBound - range.lowerBound))
            let position = CGFloat(value - range.lowerBound) / span * geo.size.width
            let zero = range.lowerBound < 0 ? CGFloat(-range.lowerBound) / span * geo.size.width : 0
            ZStack(alignment: .leading) {
                StudioSurface.tileDark
                tint.opacity(0.7)
                    .frame(width: abs(position - zero))
                    .offset(x: min(position, zero)) // grid: ok value bar fill
                HStack {
                    Text(label).lineLimit(1)
                    Spacer(minLength: Space.xs)
                    Text("\(value)")
                }
                .font(.caption2.weight(.bold).monospacedDigit())
                .padding(.horizontal, Space.sm)
            }
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let ratio = min(max(drag.location.x / max(1, geo.size.width), 0), 1)
                set(range.lowerBound + Int((ratio * span).rounded()))
            })
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            set(min(max(value + (direction == .increment ? 1 : -1), range.lowerBound), range.upperBound))
        }
    }
}

private struct A4Fader: View {
    var value: Int
    var label: String
    var set: (Int) -> Void

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                StudioSurface.encoderWell
                LinearGradient(colors: [StudioSurface.colliderCrimson, StudioSurface.colliderCyan], startPoint: .bottom, endPoint: .top)
                    .frame(height: geo.size.height * CGFloat(value) / 127)
                Text("\(value)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .shadow(radius: 2)
                    .frame(maxHeight: .infinity)
            }
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let ratio = 1 - min(max(drag.location.y / max(1, geo.size.height), 0), 1)
                set(Int((ratio * 127).rounded()))
            })
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in set(min(max(value + (direction == .increment ? 4 : -4), 0), 127)) }
    }
}
