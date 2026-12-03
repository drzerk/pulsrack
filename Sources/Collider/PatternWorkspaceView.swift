import AppKit
import SwiftUI
import ColliderKit

// MARK: - SCREEN 4: Step matrix, Track tools and generators

struct PatternWorkspaceView: View {
    @Environment(AppModel.self) private var model
    @State private var showEuclid = false
    @State private var confirmStore = false

    private static let banks = ["A", "B", "C", "D", "E", "F", "G", "H"]
    private var trackIndex: Int { min(max(model.selectedTrackNumber - 1, 0), 11) }
    private var track: RytmTrackSequence { model.livePattern.tracks[trackIndex] }
    private var firstStep: Int { model.patternStepsShown == 64 ? 0 : model.activeSequencerBar / 2 * 32 }

    var body: some View {
        VStack(spacing: Space.xs) {
            ColliderSnapshotStrip(usePatternSnapshots: true)
                .frame(maxWidth: .infinity)
                .gridProbe("ptn-snaps", area: "ptn-page")
            HStack(spacing: Space.xs) {
                matrix
                rail
            }
            .gridProbe("ptn-led-matrix", area: "ptn-page")
            if model.patternDetail != .none { detailBar }
            controls
                .frame(height: 176)
                .gridProbe("ptn-controls", area: "ptn-page")
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("ptn-page", inset: Space.sm)
        .confirmationDialog(
            "Overwrite \(model.occupiedSlots(inBank: model.patternSnapshotBank)) Patterns in Bank \(Self.banks[model.patternSnapshotBank])?",
            isPresented: $confirmStore
        ) {
            Button("Overwrite", role: .destructive) { model.storePatternSnapshots(inBank: model.patternSnapshotBank) }
        } message: {
            Text("This cannot be undone.")
        }
    }

    // MARK: Step matrix

    private var matrix: some View {
        VStack(spacing: 2) {
            mfxRow
            ForEach(Array((0..<12).reversed()), id: \.self) { trackRow($0) }
        }
        .padding(Space.xs)
        .background(StudioSurface.card)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var stepCount: Int { model.patternStepsShown }

    private var mfxRow: some View {
        HStack(spacing: Space.xs) {
            Text("MFX Track")
                .font(.caption2.weight(.bold))
                .foregroundStyle(StudioSurface.colliderCyan)
                .frame(width: 144, alignment: .trailing)
            HStack(spacing: 2) {
                ForEach(0..<stepCount, id: \.self) { offset in
                    let index = firstStep + offset
                    let on = model.livePattern.mfxSteps?[index] ?? false
                    dot(on: on, color: StudioSurface.colliderCyan, strong: offset % 4 == 0, marked: false, label: "MFX step \(index + 1)") {
                        var next = model.livePattern
                        var steps = next.mfxSteps ?? Array(repeating: false, count: 64)
                        steps[index].toggle()
                        next.mfxSteps = steps
                        model.replacePattern(next, "MFX Step")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func trackRow(_ idx: Int) -> some View {
        let seq = model.livePattern.tracks[idx]
        let role = RytmTrackRole(rawValue: seq.trackNumber) ?? .bd
        let selected = model.selectedTrackNumber == seq.trackNumber
        let kitTrack = model.liveKit.tracks[idx]

        return HStack(spacing: Space.xs) {
            HStack(spacing: Space.xs) {
                Button {
                    model.selectedTrackNumber = seq.trackNumber
                } label: {
                    Text("\(seq.trackNumber) \(role.code)")
                        .font(.caption2.weight(.heavy).monospacedDigit())
                        .foregroundStyle(selected ? StudioSurface.colliderCyan : .secondary)
                        .frame(width: 40, alignment: .trailing)
                }
                .buttonStyle(.plain)

                Menu(seq.speed?.rawValue ?? TrackSpeed.normal.rawValue) {
                    ForEach(TrackSpeed.allCases) { speed in
                        Button(speed.rawValue) { model.livePattern.tracks[idx].speed = speed }
                    }
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .font(.caption2.weight(.bold))
                .frame(width: 32, height: 16)
                .background(StudioSurface.colliderMagenta.opacity(selected ? 0.8 : 0.4), in: RoundedRectangle(cornerRadius: 2))

                letter("M", on: kitTrack.isMuted, color: StudioSurface.colliderCrimson, off: StudioSurface.muteGreen, help: "Mute") {
                    model.liveKit.tracks[idx].isMuted.toggle()
                }
                letter("S", on: kitTrack.isSoloed, color: StudioSurface.colliderSandGold, off: .secondary, help: "Solo") {
                    model.liveKit.tracks[idx].isSoloed.toggle()
                }
                letter("L", on: seq.isLocked, color: StudioSurface.lockGold, off: .secondary, help: "Lock") {
                    model.livePattern.tracks[idx].isLocked.toggle()
                }
                letter("C", on: false, color: .secondary, off: .secondary, help: "Clear Track") {
                    model.replacePattern(PatternTools.apply(.clearAll, to: model.livePattern, tracks: [idx]), "Clear T\(seq.trackNumber)")
                }
            }
            .frame(width: 144, alignment: .trailing)

            HStack(spacing: 2) {
                ForEach(0..<stepCount, id: \.self) { offset in
                    let sIdx = firstStep + offset
                    let step = seq.steps[sIdx]
                    let marked = model.patternDetail == .pLocks
                        ? !step.pLocks.isEmpty
                        : step.condition != .always || step.microtiming != 0 || step.retrigEnabled
                    let focused = model.patternDetail == .trig && selected && model.selectedStepIndex == sIdx
                    dot(
                        on: step.isEnabled,
                        color: StudioSurface.colliderCrimson,
                        strong: offset % 4 == 0,
                        marked: step.isEnabled && marked,
                        label: "\(role.code) step \(sIdx + 1)"
                    ) {
                        model.selectedTrackNumber = seq.trackNumber
                        // With the Trig panel open, a plain click picks the step; Option-click still toggles it.
                        if model.patternDetail == .trig && !NSEvent.modifierFlags.contains(.option) {
                            model.selectedStepIndex = sIdx
                        } else {
                            model.toggleStep(sIdx, trackNumber: seq.trackNumber)
                        }
                    }
                    .opacity(sIdx < seq.length ? 1 : 0.28)
                    .overlay { if focused { Circle().strokeBorder(Color.primary, lineWidth: 2) } }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func letter(_ title: String, on: Bool, color: Color, off: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.heavy))
                .foregroundStyle(on ? color : off)
                .frame(width: 12, height: 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    private func dot(on: Bool, color: Color, strong: Bool, marked: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(on ? color : Color.clear)
                Circle().strokeBorder(on ? color : StudioSurface.encoderRingTrack, lineWidth: strong ? 1.5 : 1) // grid: ok LED ring stroke
                if marked { Circle().fill(Color.white).frame(width: 4, height: 4) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(on ? "on" : "off")
    }

    // MARK: Right rail

    private var rail: some View {
        VStack(spacing: 2) {
            ColliderActionTile(label: "ALL", isActive: model.patternEditAllTracks) { model.patternEditAllTracks.toggle() }
            ColliderActionTile(label: "\(model.patternStepsShown)") {
                model.patternStepsShown = model.patternStepsShown == 16 ? 32 : model.patternStepsShown == 32 ? 64 : 16
            }
            ColliderActionTile(label: "TD", isActive: model.patternDetail == .trig) {
                model.patternDetail = model.patternDetail == .trig ? .none : .trig
            }
            ColliderActionTile(label: "PL", isActive: model.patternDetail == .pLocks) {
                model.patternDetail = model.patternDetail == .pLocks ? .none : .pLocks
            }
            ColliderActionTile(label: "1", isActive: model.patternStepsShown != 64 && firstStep == 0) { model.activeSequencerBar = 0 }
            ColliderActionTile(label: "2", isActive: model.patternStepsShown != 64 && firstStep == 32) { model.activeSequencerBar = 2 }
            ColliderActionTile(label: "UNDO") { model.undo() }
            ColliderActionTile(label: "REDO") { model.redo() }
        }
        .frame(width: 48)
    }

    // MARK: Trig and P-Lock panel

    private var detailBar: some View {
        @Bindable var model = model
        let t = trackIndex
        let s = min(max(model.selectedStepIndex, 0), 63)
        let step = model.livePattern.tracks[t].steps[s]

        return HStack(spacing: Space.lg) {
            if model.patternDetail == .trig {
                Text("T\(t + 1) · Step \(s + 1)").font(.caption.weight(.heavy))
                Toggle("Trig", isOn: $model.livePattern.tracks[t].steps[s].isEnabled)
                Stepper("Note \(step.noteOffset)", value: $model.livePattern.tracks[t].steps[s].noteOffset, in: -24...24)
                Stepper("Velocity \(step.velocity)", value: $model.livePattern.tracks[t].steps[s].velocity, in: 1...127)
                Stepper("Length \(step.length)", value: $model.livePattern.tracks[t].steps[s].length, in: 1...127)
                Stepper("Micro \(step.microtiming)", value: $model.livePattern.tracks[t].steps[s].microtiming, in: -23...23)
                Toggle("Retrig", isOn: $model.livePattern.tracks[t].steps[s].retrigEnabled)
                Picker("Condition", selection: $model.livePattern.tracks[t].steps[s].condition) {
                    ForEach(TrigCondition.allCases) { Text($0.rawValue).tag($0) }
                }
                .frame(width: 168)
            } else {
                let locked = model.livePattern.tracks[t].steps.filter { !$0.pLocks.isEmpty }
                Text("T\(t + 1) · \(locked.count) steps with P-Locks").font(.caption.weight(.heavy))
                Text(locked.prefix(4).map { s in
                    "\(s.stepIndex + 1): " + s.pLocks.map { "\($0.destination) \($0.value)" }.joined(separator: ", ")
                }.joined(separator: "   "))
                    .font(.caption.monospaced())
                    .lineLimit(1)
                Spacer()
                Button("Random") { model.editPattern(.randomPLocks, "Random P-Locks") }
                Button("Clear") { model.editPattern(.clearPLocks, "Clear P-Locks") }
            }
            Spacer(minLength: 0)
        }
        .font(.caption.monospacedDigit())
        .controlSize(.small)
        .padding(.horizontal, Space.md)
        .frame(height: 32)
        .background(StudioSurface.card)
    }

    // MARK: Lower control grid

    private var controls: some View {
        HStack(spacing: 2) {
            column {
                menu("Random Genre") {
                    Button("Surprise Me") { genre(GroovePreset.allCases.randomElement() ?? .techno) }
                    ForEach(GroovePreset.allCases) { g in Button(g.displayName) { genre(g) } }
                }
                menu("Drum Patterns") {
                    edit("Four on the Floor", .every(4))
                    edit("Off-Beats", .cross(8))
                    edit("Sixteenths", .every(1))
                    edit("Three over Sixteen", .cross(3))
                    edit("Five over Sixteen", .cross(5))
                }
                menu("Rand TRC") {
                    edit("Probability", .randomProbability)
                    edit("Ratios", .randomRatios)
                    edit("Clear Conditions", .clearConditions)
                }
                menu("TRC / Fills") {
                    edit("Add Fill at End", .addFill)
                    edit("Clear Conditions", .clearConditions)
                }
                value("QNT \(model.livePattern.quantize ?? 0)", [0, 32, 64, 96, 127]) { model.livePattern.quantize = $0 }
                value("SWNG \(model.livePattern.swing)", [50, 54, 58, 62, 66, 72, 80]) { model.livePattern.swing = $0 }
            }
            column {
                menu("Cross Rhythms") {
                    ForEach([3, 5, 7, 9, 11, 13], id: \.self) { hits in edit("\(hits) over \(track.length)", .cross(hits)) }
                }
                menu("Algorithms") {
                    edit("Random Trigs", .randomTrigs)
                    edit("Mirror", .mirror)
                    edit("Invert", .invert)
                    edit("Fibonacci", .fibonacci)
                    edit("Every 3rd Step", .every(3))
                }
                menu("Create New") {
                    ForEach(GroovePreset.allCases) { g in Button(g.displayName) { genre(g) } }
                    Divider()
                    Button("Empty Pattern") { model.replacePattern(RytmPattern(name: model.livePattern.name, bpm: model.livePattern.bpm), "Empty Pattern") }
                }
                menu("P-Locks") {
                    edit("Random P-Locks", .randomPLocks)
                    edit("Clear P-Locks", .clearPLocks)
                }
                value("LEN \(track.length)", [12, 16, 24, 32, 48, 64]) { length in
                    for i in model.patternTargets where !model.livePattern.tracks[i].isLocked { model.livePattern.tracks[i].length = length }
                }
                value("CHNG \(model.livePattern.chance ?? 100)", [25, 50, 75, 90, 100]) { model.livePattern.chance = $0 }
            }
            column {
                ColliderActionTile(label: "Euclid", tint: StudioSurface.colliderSandGold, isActive: showEuclid) { showEuclid.toggle() }
                    .popover(isPresented: $showEuclid, arrowEdge: .top) { euclidPopover }
                ColliderActionTile(label: "Length =") {
                    model.replacePattern(PatternTools.setLength(track.length, in: model.livePattern), "All Lengths \(track.length)")
                }
                menu("Rand Retrigs") {
                    edit("Random Retrigs", .randomRetrigs)
                    edit("Clear Retrigs", .clearRetrigs)
                }
                menu("Retrig & Tools") {
                    edit("Slower Retrigs", .halveRetrigs)
                    edit("Faster Retrigs", .doubleRetrigs)
                    edit("Random Trig Lengths", .randomLength)
                    Button("Dilla Humanize") { model.humanizePattern() }
                    Button("A4 Scale Sequence") { model.rollA4Flavor() }
                }
                value("SPD \(track.speed?.rawValue ?? TrackSpeed.normal.rawValue)", TrackSpeed.allCases, title: \.rawValue) { speed in
                    for i in model.patternTargets { model.livePattern.tracks[i].speed = speed }
                }
                value("BPM \(Int(model.livePattern.bpm))", [90, 110, 122, 128, 132, 136, 142, 160]) { model.livePattern.bpm = Double($0) }
            }
            column {
                pair("Micro", "arrow.left", "Micro Earlier", .microEarlier, "arrow.right", "Micro Later", .microLater, .microClear)
                pair("Velocity", "arrow.down", "Velocity Down", .velocityDown, "arrow.up", "Velocity Up", .velocityUp, .velocityReset)
                menu("Random") {
                    edit("Velocity", .randomVelocity)
                    edit("Micro Timing", .randomMicro)
                    edit("Trig Length", .randomLength)
                    edit("Notes", .randomNotes)
                }
                ColliderActionTile(label: "Linear") { model.editPattern(.velocityRamp, "Velocity Ramp") }
                slotGrid(title: "Load", tint: StudioSurface.colliderCrimson, bank: model.patternBankView,
                         selectBank: { model.patternBankView = $0 }) { model.loadPattern(fromSlot: model.patternBankView * 16 + $0) }
                    .frame(minHeight: 48)
            }
            column {
                ColliderActionTile(label: "Swap") { model.editPattern(.swapHalves, "Swap Halves") }
                ColliderActionTile(label: "Nudge") { model.editPattern(.nudge, "Nudge") }
                ColliderActionTile(label: "Collapse") { model.editPattern(.collapse, "Collapse") }
                ColliderActionTile(label: "Double") { model.editPattern(.double, "Double") }
                ColliderActionTile(label: "RND Notes") { model.editPattern(.randomNotes, "Random Notes") }
                ColliderActionTile(label: "CLR Notes") { model.editPattern(.clearNotes, "Clear Notes") }
            }
            column {
                arrow("arrow.up", "Move Track Up") { model.moveSelectedTrack(by: 1) }
                HStack(spacing: 2) {
                    arrow("arrow.left", "Shift Left") { model.editPattern(.shiftLeft, "Shift Left") }
                    arrow("arrow.right", "Shift Right") { model.editPattern(.shiftRight, "Shift Right") }
                }
                arrow("arrow.down", "Move Track Down") { model.moveSelectedTrack(by: -1) }
                ColliderActionTile(label: "Spread") { model.editPattern(.spread, "Spread") }
                ColliderActionTile(label: "+ Ghost") { model.editPattern(.ghosts, "Ghost Trigs") }
                ColliderActionTile(label: "CLR Page", tint: StudioSurface.colliderCrimson, filled: true) {
                    model.editPattern(.clearPage(firstStep), "Clear Page")
                }
            }
            column {
                ColliderActionTile(label: "Fill Snaps", tint: StudioSurface.colliderSandGold, filled: true) { model.fillPatternSnapshots() }
                ColliderActionTile(label: "PTN GEN", tint: StudioSurface.colliderBlue, filled: true) { model.applySelectedGroove() }
                ColliderActionTile(label: "Snaps → Bank \(Self.banks[model.patternSnapshotBank])", tint: StudioSurface.colliderSandGold, filled: true) {
                    if model.occupiedSlots(inBank: model.patternSnapshotBank) > 0 {
                        confirmStore = true
                    } else {
                        model.storePatternSnapshots(inBank: model.patternSnapshotBank)
                    }
                }
                slotGrid(title: "Target", tint: StudioSurface.muteGreen, bank: model.patternSnapshotBank,
                         selectBank: { model.patternSnapshotBank = $0 }, selectSlot: nil)
                    .frame(minHeight: 24)
                ColliderActionTile(label: "CLR All", tint: StudioSurface.colliderCrimson, filled: true) { model.editPattern(.clearAll, "Clear") }
            }
        }
    }

    private var euclidPopover: some View {
        @Bindable var model = model
        let t = trackIndex
        return Form {
            Stepper("Pulses: \(track.euclideanPulses)", value: $model.livePattern.tracks[t].euclideanPulses, in: 0...64)
            Stepper("Steps: \(track.euclideanSteps)", value: $model.livePattern.tracks[t].euclideanSteps, in: 1...64)
            Stepper("Rotate: \(track.euclideanOffset)", value: $model.livePattern.tracks[t].euclideanOffset, in: 0...63)
            Button("Apply to T\(t + 1)") { model.applyEuclideanToSelectedTrack() }
        }
        .padding(Space.lg)
        .frame(width: 224)
    }

    private func genre(_ preset: GroovePreset) {
        model.selectedGroove = preset
        model.applySelectedGroove()
    }

    private func column(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 2, content: content).frame(maxWidth: .infinity)
    }

    private func edit(_ title: String, _ edit: TrackEdit) -> some View {
        Button(title) { model.editPattern(edit, title) }
    }

    private func menu(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        Menu(title, content: content)
            .menuStyle(.button)
            .buttonStyle(.plain)
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StudioSurface.tileDark)
    }

    private func value(_ title: String, _ options: [Int], set: @escaping (Int) -> Void) -> some View {
        value(title, options, title: \.description, set: set)
    }

    private func value<T: Hashable>(_ label: String, _ options: [T], title: KeyPath<T, String>, set: @escaping (T) -> Void) -> some View {
        Menu(label) {
            ForEach(options, id: \.self) { option in Button(option[keyPath: title]) { set(option) } }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .font(.caption.weight(.bold).monospacedDigit())
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.colliderMagenta.opacity(0.32))
    }

    private func arrow(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.caption.weight(.bold))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(StudioSurface.tileDark)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private func pair(_ title: String, _ downSymbol: String, _ downTitle: String, _ down: TrackEdit,
                      _ upSymbol: String, _ upTitle: String, _ up: TrackEdit, _ reset: TrackEdit) -> some View {
        HStack(spacing: 2) {
            Text(title).font(.caption.weight(.bold)).frame(maxWidth: .infinity)
            arrow(downSymbol, downTitle) { model.editPattern(down, downTitle) }
            arrow(upSymbol, upTitle) { model.editPattern(up, upTitle) }
            arrow("xmark", "Reset \(title)") { model.editPattern(reset, "Reset \(title)") }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.tileDark)
    }

    /// Bank letters plus, when `selectSlot` is given, the sixteen slots of that bank.
    private func slotGrid(title: String, tint: Color, bank: Int, selectBank: @escaping (Int) -> Void,
                          selectSlot: ((Int) -> Void)?) -> some View {
        func cell(_ text: String, active: Bool, label: String, action: @escaping () -> Void) -> some View {
            Button(action: action) {
                Text(text)
                    .font(.system(size: 9, weight: active ? .heavy : .regular).monospacedDigit())
                    .foregroundStyle(active ? tint : .secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
        }
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { b in
                    cell(Self.banks[b], active: b == bank, label: "\(title) bank \(Self.banks[b])") { selectBank(b) }
                }
            }
            if let selectSlot {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<8, id: \.self) { c in
                            let slot = row * 8 + c
                            let filled = model.projectA.slots[bank * 16 + slot].rytmPattern != nil
                            cell("\(slot + 1)", active: filled, label: "\(title) Pattern \(Self.banks[bank])\(slot + 1)") { selectSlot(slot) }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.card)
    }
}
