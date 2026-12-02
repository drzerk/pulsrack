import AppKit
import SwiftData
import SwiftUI
import ColliderKit

// MARK: - Top Hardware Header Bar (Model Badge, Kit Selector Popover, Mode Tabs, MIDI/SysEx Controls)

struct RytmHardwareTopBar: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \KitDocument.updatedAt, order: .reverse) private var kitDocs: [KitDocument]
    @State private var showKitPopover = false

    var body: some View {
        @Bindable var model = model

        HStack(spacing: Space.md) {
            // Hardware Identity Badge
            VStack(alignment: .leading, spacing: 0) {
                Text("COLLIDER · RYTM MKII")
                    .font(.caption.weight(.heavy))
                    .tracking(1)
                    .foregroundStyle(Palette.accentText)
                Text("OS 1.70 · 12-VOICE DRUM COMPUTER")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            Divider()
                .frame(height: 28)

            // Active Kit Selector Popover
            Button {
                showKitPopover.toggle()
            } label: {
                HStack(spacing: Space.sm) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .foregroundStyle(Palette.accentText)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.liveKit.name)
                            .font(.callout.weight(.bold))
                            .lineLimit(1)
                        Text("\(kitDocs.count) Kits in Library")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, Space.md)
                .padding(.vertical, Space.xs)
                .background(StudioSurface.card, in: RoundedRectangle(cornerRadius: Radius.sm))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .strokeBorder(StudioSurface.hairline, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showKitPopover, arrowEdge: .bottom) {
                kitLibraryPopover
            }

            Spacer(minLength: Space.sm)

            // Hardware Deck Switcher (maps 1:1 to SidebarItem.allCases for ⌘1–⌘5 & Snapshot verification)
            Picker("Deck", selection: Binding(
                get: { model.sidebar ?? .kit },
                set: { model.sidebar = $0 }
            )) {
                ForEach(SidebarItem.allCases) { item in
                    Text(item.shortTitle).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 400)

            Spacer(minLength: Space.sm)

            // Hardware Quick Actions (Undo, Import, Pull, Push)
            HStack(spacing: Space.sm) {
                Button {
                    model.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .disabled(!model.canUndo)
                .help("Undo (Command-Z)")

                Button {
                    FilePanels.openImportPanel(into: model)
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .help("Import Collider.imazingapp or .syx (Shift-Command-I)")

                Button {
                    model.requestKitFromRytmWorkbuffer()
                } label: {
                    Label("Pull", systemImage: "arrow.down.circle")
                        .font(.caption.weight(.semibold))
                }
                .help("Pull live Kit from Analog Rytm workbuffer")

                Button {
                    model.pushKitToRytmWorkbuffer()
                } label: {
                    Label("Push", systemImage: "paperplane.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isSysExBusy)
                .help("Push Kit to Analog Rytm 0x80 workbuffer")
            }
            .controlSize(.small)
        }
        .padding(.horizontal, Space.margin)
        .padding(.vertical, Space.sm)
        .background(StudioSurface.cardHeader)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private var kitLibraryPopover: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack {
                Text("Kit Library (\(kitDocs.count))")
                    .font(.headline)
                Spacer()
                Button("New", systemImage: "plus") {
                    model.createNewKit()
                }
                .controlSize(.small)
                Button("Duplicate", systemImage: "plus.square.on.square") {
                    model.duplicateActiveKit()
                }
                .controlSize(.small)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: Space.xs) {
                    ForEach(kitDocs) { doc in
                        Button {
                            model.loadKitDocument(doc)
                            showKitPopover = false
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(doc.title)
                                        .font(.callout.weight(.medium))
                                        .lineLimit(1)
                                    Text(doc.summary)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if model.selectedKitDocID == doc.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Palette.accentText)
                                }
                            }
                            .padding(.horizontal, Space.sm)
                            .padding(.vertical, Space.xs)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.xs)
                                    .fill(model.selectedKitDocID == doc.id ? Palette.accent.opacity(0.15) : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(width: 320, height: 320)
        }
        .padding(Space.md)
    }
}

// MARK: - Left Hardware Deck: Authentic Analog Rytm 4×3 Velocity Pad Matrix + Pad Mode Keys

struct RytmPadMatrixDeckView: View {
    @Environment(AppModel.self) private var model

    /// Physical Analog Rytm MKII bottom-to-top row arrangement:
    /// Top row: 9 CH, 10 OH, 11 CY, 12 CB
    /// Middle row: 5 BT, 6 LT, 7 MT, 8 HT
    /// Bottom row: 1 BD, 2 SD, 3 RS, 4 CP
    private static let physicalRows: [[Int]] = [
        [9, 10, 11, 12],
        [5, 6, 7, 8],
        [1, 2, 3, 4],
    ]

    private static let chromaticNotes = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    var body: some View {
        @Bindable var model = model

        VStack(alignment: .leading, spacing: Space.md) {
            // Rytm Hardware Pad Mode Keys (TRK, MUTE, CHROM, SCENE, PERF, LINK)
            HStack(spacing: Space.xs) {
                ForEach(HardwarePadMode.allCases) { mode in
                    let active = model.hardwarePadMode == mode
                    Button {
                        model.hardwarePadMode = mode
                    } label: {
                        Text(mode.rawValue)
                            .font(.caption2.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, Space.xs)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.xs)
                                    .fill(active ? modeColor(mode) : StudioSurface.keycap)
                            )
                            .foregroundStyle(active ? Palette.onAccent : .primary)
                            .overlay(
                                RoundedRectangle(cornerRadius: Radius.xs)
                                    .strokeBorder(active ? modeColor(mode) : StudioSurface.hairline, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            // 4×3 Velocity Backlit Drum Pads
            VStack(spacing: Space.sm) {
                ForEach(Array(Self.physicalRows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: Space.sm) {
                        ForEach(row, id: \.self) { padNumber in
                            hardwarePadCell(padNumber: padNumber)
                        }
                    }
                }
            }

            // Contextual Hardware Strip beneath the 4×3 Pads (Choke Legend / Octave / QPER Quick Perf Fader)
            bottomPadControls
        }
        .padding(Space.lg)
        .frame(width: StudioLayout.leftDeckWidth)
        .background(StudioSurface.card)
        .clipShape(RoundedRectangle(cornerRadius: Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.md)
                .strokeBorder(StudioSurface.hairline, lineWidth: 1)
        )
    }

    private func modeColor(_ mode: HardwarePadMode) -> Color {
        switch mode {
        case .track: Palette.accent
        case .mute: StudioSurface.soloGreen
        case .chromatic: Color(light: 0x7C3AED, dark: 0xA78BFA)
        case .scene: StudioSurface.sceneBlue
        case .perf: Color(light: 0x0D9488, dark: 0x2DD4BF)
        case .link: StudioSurface.pLockCyan
        }
    }

    @ViewBuilder
    private func hardwarePadCell(padNumber: Int) -> some View {
        let idx = padNumber - 1
        let track = model.liveKit.tracks[idx]

        switch model.hardwarePadMode {
        case .track, .mute, .link:
            let isSelected = model.selectedTrackNumber == padNumber
            let isLinked = model.hardwarePadMode == .link && model.linkedTrackNumbers.contains(padNumber)
            let padTint: Color = model.hardwarePadMode == .mute
                ? (track.isMuted ? StudioSurface.muteRed.opacity(0.20) : StudioSurface.soloGreen.opacity(0.28))
                : (isSelected ? Palette.accent.opacity(0.24) : StudioSurface.padIdle)
            let borderTint: Color = model.hardwarePadMode == .mute
                ? (track.isMuted ? StudioSurface.muteRed : StudioSurface.soloGreen)
                : (isSelected ? Palette.accent : (isLinked ? StudioSurface.pLockCyan : StudioSurface.hairline))

            Button {
                let flags = NSEvent.modifierFlags
                if model.hardwarePadMode == .mute || flags.contains(.shift) {
                    model.liveKit.tracks[idx].isMuted.toggle()
                    model.persistActiveKitIfBound()
                } else if flags.contains(.option) {
                    model.toggleTrackLock(padNumber)
                } else if model.hardwarePadMode == .link {
                    if model.linkedTrackNumbers.contains(padNumber) {
                        model.linkedTrackNumbers.remove(padNumber)
                    } else {
                        model.linkedTrackNumbers.insert(padNumber)
                    }
                    model.padMode = .link
                    model.triggerTrackPad(padNumber)
                } else {
                    model.padMode = .pads
                    model.triggerTrackPad(padNumber)
                }
            } label: {
                VStack(alignment: .leading, spacing: Space.xs) {
                    HStack(spacing: Space.xs) {
                        Text("\(padNumber)")
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        if track.isLocked {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(StudioSurface.lockGold)
                        }
                        Circle()
                            .fill(track.isMuted ? StudioSurface.muteRed : StudioSurface.soloGreen)
                            .frame(width: Space.sm, height: Space.sm)
                    }

                    Text(track.role.code)
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(isSelected ? Palette.accentText : .primary)

                    HStack(spacing: Space.xs) {
                        Text(track.machine.shortCode)
                            .font(.caption2.monospaced().weight(.medium))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        if let partner = track.role.chokePartner {
                            Text("⇄\(partner.code)")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(Space.sm)
                .frame(maxWidth: .infinity, minHeight: StudioLayout.hardwarePadHeight)
                .background(RoundedRectangle(cornerRadius: Radius.sm).fill(padTint))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .strokeBorder(borderTint, lineWidth: isSelected || isLinked ? 2 : 1)
                )
            }
            .buttonStyle(.plain)
            .help("Pad \(padNumber): \(track.role.title) (\(track.machine.name)) — Click select/trigger, Shift-click Mute, Option-click Lock")

        case .chromatic:
            let semitone = idx
            let noteName = Self.chromaticNotes[semitone % 12]
            Button {
                model.triggerChromaticNote(semitoneOffset: semitone)
            } label: {
                VStack(spacing: Space.xs) {
                    Text(noteName)
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(semitone == 0 ? Palette.accentText : .primary)
                    Text("T\(model.selectedTrackNumber) \(semitone == 0 ? "Root" : "+\(semitone)")")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: StudioLayout.hardwarePadHeight)
                .background(
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .fill(noteName.contains("#") ? StudioSurface.encoderWell : StudioSurface.padIdle)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .strokeBorder(semitone == 0 ? Palette.accent : StudioSurface.hairline, lineWidth: semitone == 0 ? 2 : 1)
                )
            }
            .buttonStyle(.plain)

        case .scene:
            let scene = model.liveKit.scenes[idx]
            let isActive = model.liveKit.activeSceneIndex == idx
            Button {
                if NSEvent.modifierFlags.contains(.option) {
                    model.liveKit.scenes[idx].isLocked.toggle()
                } else {
                    model.liveKit.activeSceneIndex = isActive ? nil : idx
                    model.selectedScenePadIndex = idx
                }
            } label: {
                VStack(alignment: .leading, spacing: Space.xs) {
                    HStack {
                        Text("S\(padNumber)")
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(isActive ? StudioSurface.sceneBlue : .primary)
                        Spacer()
                        Image(systemName: scene.isLocked ? "lock.fill" : "lock.open")
                            .font(.caption2)
                            .foregroundStyle(scene.isLocked ? StudioSurface.lockGold : .secondary)
                    }
                    Spacer(minLength: 0)
                    Text("\(scene.assignedCount) Locks")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(Space.sm)
                .frame(maxWidth: .infinity, minHeight: StudioLayout.hardwarePadHeight)
                .background(
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .fill(isActive ? StudioSurface.sceneBlue.opacity(0.24) : StudioSurface.padIdle)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .strokeBorder(isActive ? StudioSurface.sceneBlue : StudioSurface.hairline, lineWidth: isActive ? 2 : 1)
                )
            }
            .buttonStyle(.plain)

        case .perf:
            let perf = model.liveKit.performances[idx]
            let isSelected = model.selectedPerfPadIndex == idx
            Button {
                if NSEvent.modifierFlags.contains(.option) {
                    model.liveKit.performances[idx].isLocked.toggle()
                } else {
                    model.selectedPerfPadIndex = idx
                }
            } label: {
                VStack(alignment: .leading, spacing: Space.xs) {
                    HStack {
                        Text("P\(padNumber)")
                            .font(.headline.weight(.heavy))
                        Spacer()
                        Image(systemName: perf.isLocked ? "lock.fill" : "lock.open")
                            .font(.caption2)
                            .foregroundStyle(perf.isLocked ? StudioSurface.lockGold : .secondary)
                    }
                    Spacer(minLength: 0)
                    Text("Val \(perf.depth)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(perf.depth > 0 ? Palette.accentText : .secondary)
                }
                .padding(Space.sm)
                .frame(maxWidth: .infinity, minHeight: StudioLayout.hardwarePadHeight)
                .background(
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .fill(perf.depth > 0 ? Palette.accent.opacity(0.22) : StudioSurface.padIdle)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.sm)
                        .strokeBorder(isSelected ? Palette.accent : StudioSurface.hairline, lineWidth: isSelected ? 2 : 1)
                )
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var bottomPadControls: some View {
        @Bindable var model = model

        switch model.hardwarePadMode {
        case .perf:
            let pIdx = RytmParameter.clamp(model.selectedPerfPadIndex, min: 0, max: 11)
            HStack(spacing: Space.sm) {
                Text("QPER P\(pIdx + 1)")
                    .font(.caption.weight(.bold).monospacedDigit())
                Slider(
                    value: Binding(
                        get: { Double(model.liveKit.performances[pIdx].depth) },
                        set: { model.liveKit.performances[pIdx].depth = Int($0.rounded()) }
                    ),
                    in: 0...127
                )
                Button("Commit") {
                    model.commitPerformancesToKit()
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }
        case .chromatic:
            HStack {
                Stepper("Octave \(model.chromaticOctave >= 0 ? "+\(model.chromaticOctave)" : "\(model.chromaticOctave)")", value: $model.chromaticOctave, in: -2...2)
                    .font(.caption.monospacedDigit())
                    .controlSize(.small)
                Spacer()
                Text("Playing T\(model.selectedTrackNumber) \(model.selectedTrack.role.code)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        default:
            HStack(spacing: Space.sm) {
                Toggle("All Tracks Link", isOn: $model.allTracksLink)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.caption)
                Spacer()
                Button(model.selectedTrack.isLocked ? "Unlock T\(model.selectedTrackNumber)" : "Lock T\(model.selectedTrackNumber)", systemImage: model.selectedTrack.isLocked ? "lock.fill" : "lock.open") {
                    model.toggleTrackLock(model.selectedTrackNumber)
                }
                .controlSize(.small)
            }
        }
    }
}

// MARK: - Upper-Right Hardware Module: Analog Rytm MKII OLED Screen + 4×2 A–H Data Entry Encoders + Page Keys

struct RytmOLEDAndEncodersModule: View {
    @Environment(AppModel.self) private var model

    private static let encoderLetters = ["A", "B", "C", "D", "E", "F", "G", "H"]
    private static let voicePages: [RytmPageKind] = [.trig, .synth, .sample, .filter, .amp, .lfo]
    private static let fxPages: [RytmPageKind] = [.delay, .reverb, .distortion, .compressor, .fxLFO]

    private let encoderColumns = Array(repeating: GridItem(.flexible(minimum: 76), spacing: Space.sm), count: 4)

    var body: some View {
        @Bindable var model = model
        let page = activeResolvedPage
        let isFX = Self.fxPages.contains(model.activeHardwarePage)
        let targetTrackNum = isFX ? 13 : model.selectedTrackNumber
        let parentLocked = model.liveKit.isLocked || (isFX ? model.liveKit.mfx.isLocked : model.selectedTrack.isLocked)

        VStack(alignment: .leading, spacing: Space.md) {
            HStack(alignment: .top, spacing: Space.lg) {
                // Authentic Analog Rytm MKII OLED Display
                oledScreen(page: page, isFX: isFX)
                    .frame(minWidth: 320, maxWidth: .infinity)

                // 4×2 Data Entry Encoders (A B C D / E F G H)
                VStack(alignment: .leading, spacing: Space.sm) {
                    HStack {
                        Text("DATA ENTRY · \(page.kind.title.uppercased())")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            model.togglePageLock(trackNumber: targetTrackNum, pageKind: page.kind)
                        } label: {
                            Label(page.isLocked ? "Page Locked" : "Lock Page", systemImage: page.isLocked ? "lock.fill" : "lock.open")
                                .font(.caption2)
                                .foregroundStyle(page.isLocked ? StudioSurface.lockGold : .secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    LazyVGrid(columns: encoderColumns, spacing: Space.sm) {
                        ForEach(0..<8, id: \.self) { slotIdx in
                            if page.parameters.indices.contains(slotIdx) {
                                let param = page.parameters[slotIdx]
                                VStack(spacing: 0) {
                                    Text(Self.encoderLetters[slotIdx])
                                        .font(.system(size: 9, weight: .heavy).monospaced())
                                        .foregroundStyle(.secondary)
                                    RotaryEncoderView(
                                        parameter: param,
                                        accent: StudioSurface.pageAccent(page.kind),
                                        isSelected: model.selectedParam == SelectedParamFocus(trackNumber: targetTrackNum, pageKind: page.kind, paramIndex: slotIdx),
                                        isEffectivelyLocked: parentLocked || page.isLocked || param.isLocked,
                                        onSelect: {
                                            model.selectedParam = SelectedParamFocus(trackNumber: targetTrackNum, pageKind: page.kind, paramIndex: slotIdx)
                                        },
                                        onChange: { newVal in
                                            model.updateParameter(trackNumber: targetTrackNum, pageKind: page.kind, paramIndex: slotIdx, newValue: newVal)
                                        },
                                        onToggleLock: {
                                            model.toggleParameterLock(trackNumber: targetTrackNum, pageKind: page.kind, paramIndex: slotIdx)
                                        }
                                    )
                                }
                            } else {
                                emptyEncoderSlot(letter: Self.encoderLetters[slotIdx])
                            }
                        }
                    }
                }
                .frame(width: 368)
            }

            // Hardware Parameter Page Keys ([TRIG] [SRC] [SMP] [FLTR] [AMP] [LFO] | [DEL] [REV] [DST] [CMP] [FXL] + Machine Picker)
            HStack(spacing: Space.xs) {
                ForEach(Self.voicePages) { kind in
                    pageKeyButton(kind, label: kind == .synth ? "SRC" : kind.shortCode)
                }

                Divider()
                    .frame(height: 24)
                    .padding(.horizontal, Space.xs)

                ForEach(Self.fxPages) { kind in
                    pageKeyButton(kind, label: kind.shortCode)
                }

                Spacer(minLength: Space.xs)

                Menu {
                    ForEach(model.selectedTrack.role.allowedMachines) { machine in
                        Button {
                            model.activeHardwarePage = .synth
                            model.setMachine(machine, forTrack: model.selectedTrackNumber)
                        } label: {
                            Text(machine.isOS170Addition ? "\(machine.name) (OS 1.70)" : machine.name)
                        }
                    }
                } label: {
                    Label("SRC: \(model.selectedTrack.machine.name)", systemImage: "cpu")
                        .font(.caption.weight(.semibold))
                }
                .controlSize(.small)
                .fixedSize()
            }
        }
        .padding(Space.lg)
        .background(StudioSurface.card)
        .clipShape(RoundedRectangle(cornerRadius: Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.md)
                .strokeBorder(StudioSurface.hairline, lineWidth: 1)
        )
    }

    private var activeResolvedPage: RytmPage {
        if Self.fxPages.contains(model.activeHardwarePage) {
            return model.liveKit.mfx.page(for: model.activeHardwarePage) ?? model.liveKit.mfx.delayPage
        }
        return model.selectedTrack.sound.page(for: model.activeHardwarePage) ?? model.selectedTrack.sound.synthPage
    }

    private func pageKeyButton(_ kind: RytmPageKind, label: String) -> some View {
        let active = model.activeHardwarePage == kind
        let accent = StudioSurface.pageAccent(kind)
        return Button {
            model.activeHardwarePage = kind
            let tNum = Self.fxPages.contains(kind) ? 13 : model.selectedTrackNumber
            model.selectedParam = SelectedParamFocus(trackNumber: tNum, pageKind: kind, paramIndex: 0)
        } label: {
            Text(label)
                .font(.caption2.weight(.heavy).monospaced())
                .padding(.horizontal, Space.sm)
                .padding(.vertical, Space.xs)
                .background(
                    RoundedRectangle(cornerRadius: Radius.xs)
                        .fill(active ? accent : StudioSurface.keycap)
                )
                .foregroundStyle(active ? Palette.onAccent : .primary)
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.xs)
                        .strokeBorder(active ? accent : StudioSurface.hairline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func emptyEncoderSlot(letter: String) -> some View {
        VStack(spacing: Space.xs) {
            Text(letter)
                .font(.system(size: 9, weight: .heavy).monospaced())
                .foregroundStyle(.secondary.opacity(0.5))
            Circle()
                .strokeBorder(StudioSurface.encoderRingTrack.opacity(0.5), lineWidth: 2)
                .frame(width: StudioLayout.encoderDialSize, height: StudioLayout.encoderDialSize)
            Text("—")
                .font(.caption2)
                .foregroundStyle(.secondary.opacity(0.5))
            Text(" ")
                .font(.caption)
        }
        .frame(width: StudioLayout.encoderCellWidth)
        .padding(.vertical, Space.xs)
    }

    private func oledScreen(page: RytmPage, isFX: Bool) -> some View {
        let track = model.selectedTrack
        return VStack(alignment: .leading, spacing: Space.sm) {
            // OLED Top Status Row
            HStack {
                Text(isFX ? "FX TRACK · MASTER" : "TRK \(String(format: "%02d", track.trackNumber)) [\(track.role.code)] · \(track.machine.name.uppercased())")
                    .font(.caption.monospaced().weight(.bold))
                    .foregroundStyle(Palette.accent)
                Spacer()
                Text("BPM \(Int(model.livePattern.bpm))")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(StudioSurface.oledInk)
            }

            // OLED Vector Curve Display (Filter Response / Envelope / Synth Transient / LFO Wave)
            Canvas { context, size in
                let midY = size.height / 2
                var baseline = Path()
                baseline.move(to: CGPoint(x: 0, y: midY))
                baseline.addLine(to: CGPoint(x: size.width, y: midY))
                context.stroke(baseline, with: .color(StudioSurface.oledSecondary.opacity(0.25)), lineWidth: 1)

                var curve = Path()
                let steps = 80
                for i in 0...steps {
                    let t = Double(i) / Double(steps)
                    let x = CGFloat(t) * size.width
                    let yNorm = oledCurveSample(page: page, t: t)
                    let y = CGFloat(1.0 - yNorm) * (size.height - 16) + 8
                    if i == 0 {
                        curve.move(to: CGPoint(x: x, y: y))
                    } else {
                        curve.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                context.stroke(
                    curve,
                    with: .color(StudioSurface.pageAccent(page.kind)),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                )
            }
            .frame(maxWidth: .infinity, minHeight: 84, maxHeight: 96)

            // OLED Bottom Readout Strip
            HStack {
                Text("KIT: \(model.liveKit.name)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(StudioSurface.oledInk)
                    .lineLimit(1)
                Spacer()
                Text(model.statusMessage)
                    .font(.caption2.monospaced())
                    .foregroundStyle(StudioSurface.oledSecondary)
                    .lineLimit(1)
            }
        }
        .padding(Space.md)
        .frame(minHeight: StudioLayout.oledHeight)
        .background(StudioSurface.oledBezel)
        .clipShape(RoundedRectangle(cornerRadius: Radius.sm))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.sm)
                .strokeBorder(StudioSurface.hairline, lineWidth: 2)
        )
    }

    private func oledCurveSample(page: RytmPage, t: Double) -> Double {
        switch page.kind {
        case .filter:
            let cutoff = (page[short: "FRQ"]?.normalized ?? 0.8) * 0.8 + 0.1
            let res = page[short: "RES"]?.normalized ?? 0.1
            let dist = t - cutoff
            let pass = 1.0 / (1.0 + exp(dist * 18.0))
            let peak = res * 0.48 * exp(-pow(dist / 0.06, 2))
            return min(max((pass * 0.55 + peak), 0.05), 0.95)
        case .amp:
            let atk = max(0.03, (page[short: "ATK"]?.normalized ?? 0.0) * 0.25)
            let hld = (page[short: "HLD"]?.normalized ?? 0.1) * 0.25
            let dec = max(0.08, (page[short: "DEC"]?.normalized ?? 0.7) * 0.45)
            if t < atk { return t / atk * 0.88 + 0.06 }
            if t < atk + hld { return 0.94 }
            let rem = (t - atk - hld) / dec
            return max(0.06, 0.94 * exp(-rem * 3.0))
        case .lfo, .fxLFO:
            let spd = max(1.0, (page[short: "SPD"]?.normalized ?? 0.5) * 6.0)
            let dep = ((page[short: "DEP"]?.normalized ?? 0.5) - 0.5) * 0.85
            return 0.5 + sin(t * .pi * 2.0 * spd) * dep
        default:
            let tune = 3.0 + (page.parameters.first?.normalized ?? 0.5) * 9.0
            let dec = max(0.15, (page[short: "DEC"]?.normalized ?? 0.55))
            let env = exp(-t / (dec * 0.65))
            return 0.5 + sin(t * .pi * 2.0 * tune * (1.0 + (1.0 - t) * 0.8)) * 0.42 * env
        }
    }
}

// MARK: - Collider Secondary Strip (Flavors, Snapshot A↔B Morph, Retrig/VelMod Quick Bar)

struct RytmColliderQuickDeck: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let tIdx = RytmParameter.clamp(model.selectedTrackNumber - 1, min: 0, max: 11)

        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: Space.md) {
                Label("COLLIDER GENERATORS", systemImage: "sparkles")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Palette.accentText)

                Picker("Flavor", selection: $model.selectedFlavor) {
                    ForEach(KitFlavor.allCases) { flavor in
                        Text(flavor.rawValue).tag(flavor)
                    }
                }
                .labelsHidden()
                .frame(width: 104)

                Toggle("Swap Engines", isOn: $model.flavorChangesMachines)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.caption)

                Button("Roll Flavor (⌘R)", systemImage: "dice.fill") {
                    model.rollSelectedFlavor()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Divider()
                    .frame(height: 20)

                Text("MORPH S\(model.liveBank.slotA + 1)↔S\(model.liveBank.slotB + 1)")
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(.secondary)

                Slider(
                    value: Binding(
                        get: { model.morphPosition },
                        set: { model.scrubMorph(to: $0) }
                    ),
                    in: 0...1
                )
                .frame(minWidth: 100, maxWidth: 160)

                Text("\(Int((model.morphPosition * 100).rounded()))%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 36, alignment: .trailing)
            }

            Divider()

            HStack(spacing: Space.lg) {
                Picker("Retrig Rate", selection: $model.liveKit.tracks[tIdx].retrig.rate) {
                    ForEach(Array(RytmRetrig.rateLabels.enumerated()), id: \.offset) { idx, label in
                        Text(label).tag(idx)
                    }
                }
                .controlSize(.small)
                .frame(width: 148)

                Toggle("Retrig Always On", isOn: $model.liveKit.tracks[tIdx].retrig.alwaysOn)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.caption)

                Picker("Vel Mod 1", selection: $model.liveKit.tracks[tIdx].velocityMods[0].destinationCode) {
                    ForEach(RytmDestination.allCases) { dest in
                        Text(dest.label).tag(dest.rawValue)
                    }
                }
                .controlSize(.small)
                .frame(width: 196)

                Stepper("Mod \(model.liveKit.tracks[tIdx].velocityMods[0].amount)", value: $model.liveKit.tracks[tIdx].velocityMods[0].amount, in: -128...127)
                    .controlSize(.small)
                    .font(.caption.monospacedDigit())

                Spacer()
            }
        }
        .padding(Space.md)
        .background(StudioSurface.card)
        .clipShape(RoundedRectangle(cornerRadius: Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.md)
                .strokeBorder(StudioSurface.hairline, lineWidth: 1)
        )
    }
}

// MARK: - Bottom Full-Width Hardware Strip: 16 Mechanical Elektron Step Keys + 4 Page LEDs + Euclidean / Dilla

struct RytmStepSequencerStripView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let tIdx = RytmParameter.clamp(model.selectedTrackNumber - 1, min: 0, max: 11)
        let seq = model.livePattern.tracks[tIdx]
        let sIdx = RytmParameter.clamp(model.selectedStepIndex, min: 0, max: 63)
        let startStep = model.activeSequencerBar * 16

        VStack(spacing: Space.sm) {
            // Sequencer Control Header (Track badge, Euclidean, Groove, Dilla, Step Condition, and 4 Page LEDs)
            HStack(spacing: Space.md) {
                HStack(spacing: Space.xs) {
                    Text("SEQ · T\(seq.trackNumber) \(model.selectedTrack.role.code)")
                        .font(.caption.weight(.heavy).monospaced())
                        .foregroundStyle(Palette.accentText)
                    Text("(\(seq.activeTrigCount)/\(seq.length))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Divider().frame(height: 16)

                Stepper("Pulses \(seq.euclideanPulses)", value: $model.livePattern.tracks[tIdx].euclideanPulses, in: 0...64)
                    .controlSize(.small)
                    .font(.caption2.monospacedDigit())

                Stepper("Steps \(seq.euclideanSteps)", value: $model.livePattern.tracks[tIdx].euclideanSteps, in: 1...64)
                    .controlSize(.small)
                    .font(.caption2.monospacedDigit())

                Button("Euclidean") {
                    model.applyEuclideanToSelectedTrack()
                }
                .controlSize(.small)

                Divider().frame(height: 16)

                Picker("Groove", selection: $model.selectedGroove) {
                    ForEach(GroovePreset.allCases) { g in
                        Text(g.displayName).tag(g)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 128)

                Button("Groove") {
                    model.applySelectedGroove()
                }
                .controlSize(.small)

                Button("Dilla") {
                    model.humanizePattern()
                }
                .controlSize(.small)

                Spacer(minLength: Space.xs)

                // Inline Selected Step TRC & Velocity
                Picker("Step \(sIdx + 1) TRC", selection: $model.livePattern.tracks[tIdx].steps[sIdx].condition) {
                    ForEach(TrigCondition.allCases) { cond in
                        Text(cond.rawValue).tag(cond)
                    }
                }
                .controlSize(.small)
                .frame(width: 136)

                // Authentic Elektron 4-Page LED Switcher (1:4 .. 4:4)
                HStack(spacing: Space.xs) {
                    ForEach(0..<4, id: \.self) { bar in
                        let isBar = model.activeSequencerBar == bar
                        Button {
                            model.activeSequencerBar = bar
                        } label: {
                            HStack(spacing: Space.xs) {
                                Circle()
                                    .fill(isBar ? Palette.accent : StudioSurface.hairline)
                                    .frame(width: Space.sm, height: Space.sm)
                                Text("\(bar + 1):4")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                            }
                            .padding(.horizontal, Space.sm)
                            .padding(.vertical, Space.xs)
                            .background(
                                RoundedRectangle(cornerRadius: Radius.xs)
                                    .fill(isBar ? Palette.accent.opacity(0.16) : StudioSurface.keycap)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 16 Mechanical Elektron Step Keys in 4 Tactile Clusters of 4 (1–4 · 5–8 · 9–12 · 13–16)
            HStack(spacing: Space.lg) {
                ForEach(0..<4, id: \.self) { group in
                    HStack(spacing: Space.xs) {
                        ForEach(0..<4, id: \.self) { inGroup in
                            let offset = group * 4 + inGroup
                            let stepIndex = startStep + offset
                            mechanicalStepKey(step: seq.steps[stepIndex], inLength: stepIndex < seq.length, trackNumber: seq.trackNumber)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.vertical, Space.md)
        .background(StudioSurface.cardHeader)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func mechanicalStepKey(step: RytmStepTrig, inLength: Bool, trackNumber: Int) -> some View {
        let isSelected = model.selectedStepIndex == step.stepIndex
        let hasConditionOrMicro = step.condition != .always || step.microtiming != 0

        return Button {
            if NSEvent.modifierFlags.contains(.option) {
                model.selectedStepIndex = step.stepIndex
            } else {
                model.toggleStep(step.stepIndex, trackNumber: trackNumber)
            }
        } label: {
            VStack(spacing: Space.xs) {
                // Elektron rectangular status LED above mechanical switch
                RoundedRectangle(cornerRadius: 2)
                    .fill(step.isEnabled ? (hasConditionOrMicro ? StudioSurface.pLockCyan : Palette.accent) : StudioSurface.encoderWell)
                    .frame(width: 24, height: Space.xs)

                Text("\(step.stepIndex + 1)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(step.isEnabled ? Palette.accentText : .primary)

                Text(step.condition != .always ? step.condition.rawValue : (step.microtiming != 0 ? "\(step.microtiming > 0 ? "+" : "")\(step.microtiming)" : " "))
                    .font(.system(size: 8, weight: .bold).monospacedDigit())
                    .foregroundStyle(StudioSurface.pLockCyan)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: StudioLayout.stepKeyHeight)
            .background(
                RoundedRectangle(cornerRadius: Radius.sm)
                    .fill(step.isEnabled ? Palette.accent.opacity(0.14) : StudioSurface.keycap)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Radius.sm)
                    .strokeBorder(isSelected ? Palette.accent : StudioSurface.hairline, lineWidth: isSelected ? 2 : 1)
            )
            .opacity(inLength ? 1.0 : 0.4)
        }
        .buttonStyle(.plain)
        .help("Step \(step.stepIndex + 1) — Click to toggle Trig, Option-click to select for Condition/Microtiming")
    }
}
