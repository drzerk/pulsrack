import SwiftData
import SwiftUI
import ColliderKit

// MARK: - SCREEN 1: Authentic Collider Kit & 6-Block Watermark Dial Matrix (01_kit.png)

struct KitWorkspaceView: View {
    @Environment(AppModel.self) private var model

    private static let physicalRows: [[Int]] = [
        [9, 10, 11, 12],
        [5, 6, 7, 8],
        [1, 2, 3, 4],
    ]

    var body: some View {
        VStack(spacing: Space.xs) {
            // TOP HALF: Left 4×3 Radial-Glow Pads + Mode Rail | Right Scope Tiles + 5×7 Heuristic Action Grid
            HStack(spacing: Space.xs) {
                leftPadCluster
                rightScopeAndActionMatrix
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("kit-top-half", area: "kit-page")

            // MIDDLE RIBBON: Pink↔Cyan Morph + K1..K12 + UNDO/REDO
            ColliderSnapshotStrip(usePatternSnapshots: false)
                .frame(maxWidth: .infinity)
                .gridProbe("kit-snap-strip", area: "kit-page")

            // BOTTOM HALF: 3×2 Simultaneous Watermark 8-Dial Blocks (TRG · BDHD · SMP / FLT · AMP · LFO)
            bottomSixBlockMatrix
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .gridProbe("kit-dial-matrix", area: "kit-page")

            // Bottom Sub-Tabs (TRK | MFX | MOD | STN) + Live Status
            HStack(spacing: Space.lg) {
                Spacer()
                ForEach(KitBottomSubTab.allCases) { sub in
                    let on = model.kitSubTab == sub
                    Button {
                        model.kitSubTab = sub
                    } label: {
                        VStack(spacing: 2) {
                            Text(sub.rawValue)
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(on ? StudioSurface.colliderSandGold : .secondary)
                            Rectangle()
                                .fill(on ? StudioSurface.colliderSandGold : Color.clear)
                                .frame(width: 28, height: 2)
                        }
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text(model.statusMessage)
                    .font(.system(size: 10).monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(height: 20)
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("kit-page", inset: Space.sm)
    }

    private var leftPadCluster: some View {
        HStack(spacing: 2) {
            // Far-left vertical rail: Track, Init, Solo, Mute, Trig, Link
            VStack(spacing: 2) {
                ForEach(HardwarePadMode.allCases) { mode in
                    ColliderActionTile(
                        label: mode.rawValue,
                        tint: StudioSurface.colliderSlate,
                        isActive: model.hardwarePadMode == mode
                    ) {
                        model.hardwarePadMode = mode
                    }
                }
            }
            .frame(width: 48)

            if model.rigMode == .analogFour {
                // Analog Four 3×2 Radial-Glow Synth/FX/CV Voice Pads
                VStack(spacing: 2) {
                    ForEach(0..<2, id: \.self) { r in
                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { c in
                                let tNum = r * 3 + c + 1
                                let voice = model.liveA4Kit.tracks[tNum - 1]
                                ColliderGlowPad(
                                    title: voice.name,
                                    subtitle: voice.roleLabel,
                                    topBadge: "A4·\(tNum)",
                                    glowColor: tNum <= 4 ? StudioSurface.colliderBlue : StudioSurface.colliderMagenta,
                                    isSelected: model.selectedA4TrackNumber == tNum,
                                    isLocked: voice.isLocked,
                                    isMuted: voice.isMuted
                                ) {
                                    model.selectedA4TrackNumber = tNum
                                    model.triggerChromaticNote(semitoneOffset: 0)
                                }
                            }
                        }
                    }
                }
            } else {
                // Analog Rytm 4×3 Radial-Glow Emerald Drum Pads
                VStack(spacing: 2) {
                    ForEach(Array(Self.physicalRows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 2) {
                            ForEach(row, id: \.self) { padNum in
                                let track = model.liveKit.tracks[padNum - 1]
                                ColliderGlowPad(
                                    title: track.machine.shortCode,
                                    subtitle: track.role.code,
                                    topBadge: "\(padNum)",
                                    glowColor: StudioSurface.colliderEmerald,
                                    isSelected: model.selectedTrackNumber == padNum,
                                    isLocked: track.isLocked,
                                    isMuted: track.isMuted
                                ) {
                                    handlePadPress(padNum)
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func handlePadPress(_ padNum: Int) {
        let idx = padNum - 1
        let flags = NSEvent.modifierFlags
        if model.hardwarePadMode == .mute || flags.contains(.shift) {
            model.liveKit.tracks[idx].isMuted.toggle()
        } else if model.hardwarePadMode == .solo {
            model.liveKit.tracks[idx].isSoloed.toggle()
        } else if model.hardwarePadMode == .initMode {
            model.pushUndoSnapshot()
            model.liveKit.tracks[idx] = RytmTrack(role: model.liveKit.tracks[idx].role)
        } else if flags.contains(.option) {
            model.toggleTrackLock(padNum)
        } else if model.hardwarePadMode == .link {
            if model.linkedTrackNumbers.contains(padNum) {
                model.linkedTrackNumbers.remove(padNum)
            } else {
                model.linkedTrackNumbers.insert(padNum)
            }
            model.triggerTrackPad(padNum)
        } else {
            model.triggerTrackPad(padNum)
        }
    }

    private var rightScopeAndActionMatrix: some View {
        HStack(spacing: 2) {
            VStack(spacing: 2) {
                // Upper 2-row Metallic Scope Matrix: [TRG][SYN][SMP][TRK][KIT] / [FLT][AMP][LFO][MIXER][MFX]
                HStack(spacing: 2) {
                    ColliderActionTile(label: "TRG", isActive: model.activeHardwarePage == .trig) { model.activeHardwarePage = .trig; model.kitSubTab = .trk }
                    ColliderActionTile(label: "SYN", isActive: model.activeHardwarePage == .synth) { model.activeHardwarePage = .synth; model.kitSubTab = .trk }
                    ColliderActionTile(label: "SMP", isActive: model.activeHardwarePage == .sample) { model.activeHardwarePage = .sample; model.kitSubTab = .trk }
                    ColliderActionTile(label: "TRK", tint: StudioSurface.colliderSandGold, isActive: model.kitSubTab == .trk) { model.kitSubTab = .trk }
                    ColliderActionTile(label: "KIT", tint: StudioSurface.colliderSandGold, isActive: model.allTracksLink) { model.allTracksLink.toggle() }
                }
                .frame(height: 36)

                HStack(spacing: 2) {
                    ColliderActionTile(label: "FLT", isActive: model.activeHardwarePage == .filter) { model.activeHardwarePage = .filter; model.kitSubTab = .trk }
                    ColliderActionTile(label: "AMP", isActive: model.activeHardwarePage == .amp) { model.activeHardwarePage = .amp; model.kitSubTab = .trk }
                    ColliderActionTile(label: "LFO", isActive: model.activeHardwarePage == .lfo) { model.activeHardwarePage = .lfo; model.kitSubTab = .trk }
                    ColliderActionTile(label: "MIXER", tint: StudioSurface.colliderSandGold) { model.sidebar = .mixer }
                    ColliderActionTile(label: "MFX", tint: StudioSurface.colliderSandGold, isActive: model.kitSubTab == .mfx) { model.kitSubTab = .mfx }
                }
                .frame(height: 36)

                // Dense 5-Row Heuristic Flavor & Sound-Design Action Matrix (matching 01_kit.png!)
                HStack(spacing: 2) {
                    ColliderActionTile(label: "Classic") { quickMachine(.bdClassic) }
                    ColliderActionTile(label: "Hard") { quickMachine(.bdHard) }
                    ColliderActionTile(label: "FM") { quickMachine(.bdFM) }
                    ColliderActionTile(label: "Tonal", isActive: model.selectedFlavor == .tonal) { rollFlavor(.tonal) }
                    ColliderActionTile(label: "SY Raw") { quickMachine(.syRaw) }
                    ColliderActionTile(label: "SY Chip") { quickMachine(.syChip) }
                    ColliderActionTile(label: "DVCO") { quickMachine(.syDualVCO) }
                }
                HStack(spacing: 2) {
                    ColliderActionTile(label: "Snap", isActive: model.selectedFlavor == .snap) { rollFlavor(.snap) }
                    ColliderActionTile(label: "Sparkle", isActive: model.selectedFlavor == .sparkle) { rollFlavor(.sparkle) }
                    ColliderActionTile(label: "808") { quickMachine(.bdSilky) }
                    ColliderActionTile(label: "Subs", isActive: model.selectedFlavor == .subs) { rollFlavor(.subs) }
                    ColliderActionTile(label: "HH Lab") { model.setMachine(.hhLab, forTrack: 9) }
                    ColliderActionTile(label: "Natural") { model.setMachine(.sdNatural, forTrack: 2) }
                    ColliderActionTile(label: "Acoustic") { quickMachine(.bdAcoustic) }
                }
                HStack(spacing: 2) {
                    ColliderActionTile(label: "Dirty", isActive: model.selectedFlavor == .dirty) { rollFlavor(.dirty) }
                    ColliderActionTile(label: "Dark", isActive: model.selectedFlavor == .dark) { rollFlavor(.dark) }
                    ColliderActionTile(label: "Acid 303") { model.rollA4Flavor(.acid303) }
                    ColliderActionTile(label: "Dub Chd") { model.rollA4Flavor(.dubChord) }
                    ColliderActionTile(label: "Tighten") { nudgeAllDecays(-14) }
                    ColliderActionTile(label: "Loosen") { nudgeAllDecays(14) }
                    ColliderActionTile(label: "Dilla") { model.humanizePattern() }
                }
                HStack(spacing: 2) {
                    ColliderActionTile(label: "FX ↑", tint: StudioSurface.colliderCyan) { nudgeSends(12) }
                    ColliderActionTile(label: "FX ↓", tint: StudioSurface.colliderCyan) { nudgeSends(-12) }
                    ColliderActionTile(label: "Via SCN") { model.randomizeScenes() }
                    ColliderActionTile(label: "By PRF") { model.randomizePerformances() }
                    ColliderActionTile(label: "Commit") { model.commitPerformancesToKit() }
                    ColliderActionTile(label: "RND Eng", isActive: model.flavorChangesMachines) { model.flavorChangesMachines.toggle() }
                }

                // Bottom Colored Action Strip: [MUTES] [LOCK] [UNLOCK] [SNAPS] [KIT GEN] [PTN GEN]
                HStack(spacing: 2) {
                    ColliderActionTile(label: "MUTES", tint: StudioSurface.colliderEmerald, filled: true) {
                        for i in model.liveKit.tracks.indices { model.liveKit.tracks[i].isMuted = false }
                    }
                    ColliderActionTile(label: "LOCK", tint: StudioSurface.colliderCrimson, filled: true) {
                        model.liveKit.tracks[model.selectedTrackNumber - 1].isLocked = true
                    }
                    ColliderActionTile(label: "UNLOCK", tint: StudioSurface.colliderCrimson, filled: true) {
                        for i in model.liveKit.tracks.indices { model.liveKit.tracks[i].isLocked = false }
                    }
                    ColliderActionTile(label: "SNAPS", tint: StudioSurface.colliderSandGold, filled: true) {
                        model.captureSnapshot(slot: model.liveBank.slotA)
                    }
                    ColliderActionTile(label: "KIT GEN", tint: StudioSurface.colliderUmber, filled: true) {
                        model.rollSelectedFlavor()
                    }
                    ColliderActionTile(label: "PTN GEN", tint: StudioSurface.colliderBlue, filled: true) {
                        model.applySelectedGroove()
                    }
                }
                .frame(height: 28)
            }

            // Far-right vertical rail: Rand, Morph, Save, All
            VStack(spacing: 2) {
                ColliderActionTile(label: "Rand", tint: StudioSurface.colliderCrimson) { model.rollSelectedFlavor() }
                ColliderActionTile(label: "Morph", tint: StudioSurface.colliderCyan) { model.scrubMorph(to: 0.5) }
                ColliderActionTile(label: "Save", tint: StudioSurface.colliderSandGold) { model.captureSnapshot(slot: model.liveBank.slotA) }
                ColliderActionTile(label: "All", isActive: model.allTracksLink) { model.allTracksLink.toggle() }
            }
            .frame(width: 48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var bottomSixBlockMatrix: some View {
        if model.rigMode == .analogFour {
            a4SixBlockGrid
        } else if model.kitSubTab == .mfx {
            mfxSixBlockGrid
        } else {
            rytmTrackSixBlockGrid
        }
    }

    private var rytmTrackSixBlockGrid: some View {
        let track = model.selectedTrack
        let tNum = track.trackNumber
        let locked = model.liveKit.isLocked || track.isLocked
        let selID = selectedParamID

        return VStack(spacing: Space.xs) {
            HStack(spacing: Space.xs) {
                dialBlock(watermark: "TRG", page: track.sound.trigPage, trackNumber: tNum, locked: locked, selID: selID)
                dialBlock(
                    watermark: track.machine.shortCode,
                    page: track.sound.synthPage,
                    trackNumber: tNum,
                    locked: locked,
                    selID: selID,
                    headerTitle: track.machine.name,
                    onHeader: { cycleMachine(for: track) }
                )
                dialBlock(watermark: "SMP", page: track.sound.samplePage, trackNumber: tNum, locked: locked, selID: selID)
            }
            HStack(spacing: Space.xs) {
                dialBlock(watermark: "FLT", page: track.sound.filterPage, trackNumber: tNum, locked: locked, selID: selID)
                dialBlock(watermark: "AMP", page: track.sound.ampPage, trackNumber: tNum, locked: locked, selID: selID)
                dialBlock(watermark: "LFO", page: track.sound.lfoPage, trackNumber: tNum, locked: locked, selID: selID)
            }
        }
    }

    private var mfxSixBlockGrid: some View {
        let mfx = model.liveKit.mfx
        let locked = model.liveKit.isLocked || mfx.isLocked
        let selID = selectedParamID

        return VStack(spacing: Space.xs) {
            HStack(spacing: Space.xs) {
                dialBlock(watermark: "DEL", page: mfx.delayPage, trackNumber: 13, locked: locked, selID: selID)
                dialBlock(watermark: "REV", page: mfx.reverbPage, trackNumber: 13, locked: locked, selID: selID)
                dialBlock(watermark: "DST", page: mfx.distortionPage, trackNumber: 13, locked: locked, selID: selID)
            }
            HStack(spacing: Space.xs) {
                dialBlock(watermark: "CMP", page: mfx.compressorPage, trackNumber: 13, locked: locked, selID: selID)
                dialBlock(watermark: "FXL", page: mfx.lfoPage, trackNumber: 13, locked: locked, selID: selID)
                dialBlock(watermark: "AMP", page: model.selectedTrack.sound.ampPage, trackNumber: model.selectedTrackNumber, locked: false, selID: selID)
            }
        }
    }

    private var a4SixBlockGrid: some View {
        let voice = model.selectedA4Track
        let tNum = voice.trackNumber
        return VStack(spacing: Space.xs) {
            HStack(spacing: Space.xs) {
                a4Block(voice.osc1, tNum: tNum, accent: StudioSurface.colliderBlue)
                a4Block(voice.osc2, tNum: tNum, accent: StudioSurface.colliderCyan)
                a4Block(voice.filter, tNum: tNum, accent: StudioSurface.colliderSandGold)
            }
            HStack(spacing: Space.xs) {
                a4Block(voice.amp, tNum: tNum, accent: StudioSurface.colliderMagenta)
                a4Block(voice.env, tNum: tNum, accent: StudioSurface.colliderEmerald)
                a4Block(voice.arpLFO, tNum: tNum, accent: StudioSurface.colliderBlue)
            }
        }
    }

    private func a4Block(_ page: A4Page, tNum: Int, accent: Color) -> some View {
        ColliderWatermarkDialBlock(
            watermark: page.kind.rawValue,
            parameters: page.parameters,
            accent: accent,
            parentLocked: model.selectedA4Track.isLocked,
            selectedParamID: nil,
            onSelect: { _ in },
            onChange: { idx, val in model.updateA4Parameter(trackNumber: tNum, pageKind: page.kind, paramIndex: idx, newValue: val) },
            onToggleLock: { _ in }
        )
    }

    private func dialBlock(
        watermark: String,
        page: RytmPage,
        trackNumber: Int,
        locked: Bool,
        selID: String?,
        headerTitle: String? = nil,
        onHeader: (() -> Void)? = nil
    ) -> some View {
        ColliderWatermarkDialBlock(
            watermark: watermark,
            parameters: page.parameters,
            accent: StudioSurface.pageAccent(page.kind),
            parentLocked: locked || page.isLocked,
            selectedParamID: selID,
            headerButtonTitle: headerTitle,
            onHeaderTap: onHeader,
            onSelect: { idx in model.selectedParam = SelectedParamFocus(trackNumber: trackNumber, pageKind: page.kind, paramIndex: idx) },
            onChange: { idx, val in model.updateParameter(trackNumber: trackNumber, pageKind: page.kind, paramIndex: idx, newValue: val) },
            onToggleLock: { idx in model.toggleParameterLock(trackNumber: trackNumber, pageKind: page.kind, paramIndex: idx) }
        )
    }

    private var selectedParamID: String? {
        guard let f = model.selectedParam else { return nil }
        let page = f.trackNumber == 13
            ? model.liveKit.mfx.page(for: f.pageKind)
            : model.liveKit.tracks[RytmParameter.clamp(f.trackNumber - 1, min: 0, max: 11)].sound.page(for: f.pageKind)
        guard let page, page.parameters.indices.contains(f.paramIndex) else { return nil }
        return page.parameters[f.paramIndex].id
    }

    private func rollFlavor(_ f: KitFlavor) {
        model.selectedFlavor = f
        model.rollSelectedFlavor()
    }

    private func quickMachine(_ m: RytmMachine) {
        if model.selectedTrack.role.allowedMachines.contains(m) {
            model.setMachine(m, forTrack: model.selectedTrackNumber)
        } else {
            model.setMachine(m, forTrack: 1)
        }
    }

    private func cycleMachine(for track: RytmTrack) {
        let allowed = track.role.allowedMachines.filter { $0 != .disable }
        guard let pos = allowed.firstIndex(of: track.machine) else { return }
        let next = allowed[(pos + 1) % allowed.count]
        model.setMachine(next, forTrack: track.trackNumber)
    }

    private func nudgeAllDecays(_ delta: Int) {
        model.pushUndoSnapshot()
        for i in model.liveKit.tracks.indices where !model.liveKit.tracks[i].isLocked {
            if var dec = model.liveKit.tracks[i].sound.synthPage[short: "DEC"] {
                dec.setClamped(dec.value + delta)
                model.liveKit.tracks[i].sound.synthPage[short: "DEC"] = dec
            }
        }
    }

    private func nudgeSends(_ delta: Int) {
        model.pushUndoSnapshot()
        for i in model.liveKit.tracks.indices where !model.liveKit.tracks[i].isLocked {
            model.liveKit.tracks[i].sound.ampPage.parameters[4].setClamped(model.liveKit.tracks[i].sound.ampPage.parameters[4].value + delta)
            model.liveKit.tracks[i].sound.ampPage.parameters[5].setClamped(model.liveKit.tracks[i].sound.ampPage.parameters[5].value + delta)
        }
    }
}

// MARK: - SCREEN 2: 12-Channel Crimson-to-Cyan Mixer & Triple Watermark XY Pads (02_mixer_xy.png)

struct MixerWorkspaceView: View {
    @Environment(AppModel.self) private var model

    private static let filterModes = ["LP2", "LP1", "BP", "HP1", "HP2", "BS", "PK"]

    var body: some View {
        @Bindable var model = model

        VStack(spacing: Space.xs) {
            // TOP HALF: 12 Crimson-to-Cyan Gradient Level Columns
            HStack(spacing: 2) {
                ForEach(model.liveKit.tracks) { track in
                    let idx = track.trackNumber - 1
                    let amp = track.sound.ampPage
                    ColliderGradientMixerStrip(
                        indexLabel: "\(track.trackNumber)",
                        roleCode: track.role.code,
                        level: track.level,
                        pan: amp[short: "PAN"]?.value ?? 64,
                        delaySend: amp[short: "DEL"]?.value ?? 0,
                        reverbSend: amp[short: "REV"]?.value ?? 0,
                        isMuted: track.isMuted,
                        onLevelChange: { v in model.liveKit.tracks[idx].level = v },
                        onToggleMute: { model.liveKit.tracks[idx].isMuted.toggle() }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("mixer-bars", area: "mixer-page")

            // BOTTOM HALF: Filter Mode Rail + 3 Giant Watermark XY Pads (Filter · Drive · FX) + Mixer Actions
            HStack(spacing: Space.xs) {
                VStack(spacing: 2) {
                    ForEach(Array(Self.filterModes.enumerated()), id: \.offset) { modeIdx, name in
                        let currentMode = model.selectedTrack.sound.filterPage[short: "TYP"]?.value ?? 0
                        ColliderActionTile(label: name, isActive: currentMode == modeIdx) {
                            model.updateParameter(trackNumber: model.selectedTrackNumber, pageKind: .filter, paramIndex: 6, newValue: modeIdx)
                        }
                    }
                }
                .frame(width: 40)

                ColliderWatermarkXYPad(
                    watermarkTitle: "Filter",
                    xLegend: "FREQ",
                    yLegend: "RES",
                    puckColor: StudioSurface.colliderSandGold,
                    xNormalized: $model.xyFilterX,
                    yNormalized: $model.xyFilterY,
                    onChanged: { x, y in model.applyXYFilter(x: x, y: y) }
                )

                ColliderWatermarkXYPad(
                    watermarkTitle: "Drive",
                    xLegend: "OVERDRIVE",
                    yLegend: "DISTORT",
                    puckColor: StudioSurface.colliderMagenta,
                    xNormalized: $model.xyDriveX,
                    yNormalized: $model.xyDriveY,
                    onChanged: { x, y in model.applyXYDrive(x: x, y: y) }
                )

                ColliderWatermarkXYPad(
                    watermarkTitle: "FX",
                    xLegend: "DELAY",
                    yLegend: "REVERB",
                    puckColor: StudioSurface.colliderCyan,
                    xNormalized: $model.xyFXX,
                    yNormalized: $model.xyFXY,
                    onChanged: { x, y in model.applyXYFX(x: x, y: y) }
                )

                VStack(spacing: 2) {
                    ColliderActionTile(label: "ALL", isActive: model.allTracksLink) { model.allTracksLink.toggle() }
                    ColliderActionTile(label: "Rand Mixers", tint: StudioSurface.colliderCrimson, filled: true) {
                        model.pushUndoSnapshot()
                        for i in model.liveKit.tracks.indices where !model.liveKit.tracks[i].isLocked {
                            model.liveKit.tracks[i].level = Int.random(in: 72...120)
                        }
                    }
                    ColliderActionTile(label: "Morph Mixers", tint: StudioSurface.colliderBlue, filled: true) {
                        model.scrubMorph(to: 0.5)
                    }
                    ColliderActionTile(label: "Reset Mixers", tint: StudioSurface.colliderUmber, filled: true) {
                        model.pushUndoSnapshot()
                        for i in model.liveKit.tracks.indices { model.liveKit.tracks[i].level = 110; model.liveKit.tracks[i].isMuted = false }
                    }
                    ColliderActionTile(label: "UNMUTE ALL") {
                        for i in model.liveKit.tracks.indices { model.liveKit.tracks[i].isMuted = false }
                    }
                }
                .frame(width: 108)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("mixer-xy-row", area: "mixer-page")

            // Bottom T1..T12 Selector Strip
            HStack(spacing: 2) {
                ColliderActionTile(label: "Sounds", tint: StudioSurface.colliderCrimson, filled: true) {
                    model.sidebar = .kit
                }
                .frame(width: 68)

                ForEach(1...12, id: \.self) { tNum in
                    ColliderActionTile(
                        label: "T\(tNum)",
                        tint: StudioSurface.colliderSandGold,
                        isActive: model.selectedTrackNumber == tNum,
                        filled: model.selectedTrackNumber == tNum
                    ) {
                        model.triggerTrackPad(tNum)
                    }
                }

                Button("UNDO") { model.undo() }.font(.caption2.weight(.heavy)).frame(width: 52).buttonStyle(.plain)
                Button("REDO") { model.redo() }.font(.caption2.weight(.heavy)).frame(width: 52).buttonStyle(.plain)
            }
            .frame(height: 28)
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("mixer-page", inset: Space.sm)
    }
}

// MARK: - SCREEN 3: 5-Row Radial-Glow Chromatic Pad Matrix (03_chromatic.png)

struct ChromaticWorkspaceView: View {
    @Environment(AppModel.self) private var model

    private static let rowColors: [Color] = [
        StudioSurface.colliderSandGold,
        StudioSurface.colliderEmerald,
        StudioSurface.colliderMagenta,
        StudioSurface.colliderBlue,
        StudioSurface.colliderSlate,
    ]
    private static let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    var body: some View {
        @Bindable var model = model

        VStack(spacing: Space.xs) {
            // 5 Octave Rows × 12 Glowing Velocity Pads
            VStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { row in
                    let octaveOffset = (2 - row) * 12
                    HStack(spacing: 2) {
                        ForEach(0..<12, id: \.self) { col in
                            let semitone = octaveOffset + col
                            let noteLabel = Self.noteNames[col]
                            let inScale = model.musicalScale.intervals.contains(((col - model.musicalRoot.rawValue) % 12 + 12) % 12)
                            ColliderGlowPad(
                                title: noteLabel,
                                subtitle: semitone >= 0 ? "+\(semitone)" : "\(semitone)",
                                glowColor: Self.rowColors[row],
                                isSelected: semitone == 0,
                                isDimmed: !inScale
                            ) {
                                model.triggerChromaticNote(semitoneOffset: semitone)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("chrom-grid", area: "chrom-page")

            // Track 1..12 Selector Strip
            HStack(spacing: 2) {
                ForEach(1...12, id: \.self) { tNum in
                    let sel = model.selectedTrackNumber == tNum
                    ColliderActionTile(
                        label: "\(tNum) · \(model.liveKit.tracks[tNum - 1].role.code)",
                        tint: StudioSurface.colliderSandGold,
                        isActive: sel,
                        filled: sel
                    ) {
                        model.selectedTrackNumber = tNum
                    }
                }
            }
            .frame(height: 36)
            .gridProbe("chrom-tracks", area: "chrom-page")

            Toggle("Filter Frequency Follows Note (\(model.musicalRoot.label) \(model.musicalScale.rawValue))", isOn: $model.filterFollowsNote)
                .toggleStyle(.checkbox)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(height: 24)
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("chrom-page", inset: Space.sm)
    }
}

// MARK: - SCREEN 4: 12-Track Circular Red-LED Step Matrix & Euclidean Generator (04_pattern.png)

struct PatternWorkspaceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let tIdx = RytmParameter.clamp(model.selectedTrackNumber - 1, min: 0, max: 11)
        let seq = model.livePattern.tracks[tIdx]

        VStack(spacing: Space.xs) {
            ColliderSnapshotStrip(usePatternSnapshots: true)
                .frame(maxWidth: .infinity)
                .gridProbe("ptn-snaps", area: "ptn-page")

            // Upper 62%: 12 Tracks (12 down to 1) × 32 Circular Red-LED Step Indicators
            VStack(spacing: 2) {
                ForEach(Array((0..<12).reversed()), id: \.self) { idx in
                    let trackSeq = model.livePattern.tracks[idx]
                    let role = RytmTrackRole(rawValue: trackSeq.trackNumber) ?? .bd
                    let isSelTrack = model.selectedTrackNumber == trackSeq.trackNumber

                    HStack(spacing: Space.xs) {
                        Button {
                            model.selectedTrackNumber = trackSeq.trackNumber
                        } label: {
                            HStack(spacing: Space.xs) {
                                Text("\(trackSeq.trackNumber)")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                    .frame(width: 20, alignment: .trailing)
                                Text("1×")
                                    .font(.system(size: 9, weight: .bold))
                                    .padding(.horizontal, Space.xs)
                                    .padding(.vertical, 2)
                                    .background(StudioSurface.colliderMagenta.opacity(isSelTrack ? 0.85 : 0.45), in: RoundedRectangle(cornerRadius: 2))
                                    .foregroundStyle(.white)
                                Text(role.code)
                                    .font(.caption2.weight(.heavy).monospaced())
                                    .foregroundStyle(isSelTrack ? StudioSurface.colliderCyan : .secondary)
                                    .frame(width: 28, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)

                        Button("M") { model.liveKit.tracks[idx].isMuted.toggle() }
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(model.liveKit.tracks[idx].isMuted ? StudioSurface.colliderCrimson : StudioSurface.muteGreen)
                            .buttonStyle(.plain)

                        Button("L") { model.livePattern.tracks[idx].isLocked.toggle() }
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(trackSeq.isLocked ? StudioSurface.lockGold : .secondary)
                            .buttonStyle(.plain)

                        // 32 Circular Step LEDs (Bars 1+2 or 3+4)
                        let baseStep = (model.activeSequencerBar / 2) * 32
                        HStack(spacing: 2) {
                            ForEach(0..<32, id: \.self) { offset in
                                let sIdx = baseStep + offset
                                let step = trackSeq.steps[sIdx]
                                Button {
                                    model.selectedTrackNumber = trackSeq.trackNumber
                                    model.toggleStep(sIdx, trackNumber: trackSeq.trackNumber)
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(step.isEnabled ? StudioSurface.colliderCrimson : Color.clear)
                                        Circle()
                                            .strokeBorder(
                                                step.isEnabled ? StudioSurface.colliderCrimson : StudioSurface.encoderRingTrack,
                                                lineWidth: (offset % 4 == 0) ? 1.5 : 1 // grid: ok LED ring stroke
                                            )
                                        if step.isEnabled && (step.condition != .always || step.microtiming != 0) {
                                            Circle()
                                                .fill(Color.white)
                                                .frame(width: 4, height: 4)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(Space.xs)
            .background(StudioSurface.card)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("ptn-led-matrix", area: "ptn-page")

            // Lower 34%: Collider Algorithmic & Euclidean Control Grid
            HStack(spacing: 2) {
                VStack(spacing: 2) {
                    ColliderActionTile(label: "Techno 132") { rollGroove(.techno) }
                    ColliderActionTile(label: "Electro 128") { rollGroove(.electro) }
                    ColliderActionTile(label: "Breakbeat") { rollGroove(.breakbeat) }
                    ColliderActionTile(label: "IDM Poly") { rollGroove(.idm) }
                }
                VStack(spacing: 2) {
                    ColliderActionTile(label: "Deep House") { rollGroove(.deepHouse) }
                    ColliderActionTile(label: "Dilla Pocket") { rollGroove(.boomBap) }
                    ColliderActionTile(label: "Dilla Humanize", tint: StudioSurface.colliderMagenta, filled: true) { model.humanizePattern() }
                    ColliderActionTile(label: "A4 Scale Seq", tint: StudioSurface.colliderBlue, filled: true) { model.rollA4Flavor() }
                }
                VStack(spacing: 2) {
                    Stepper("Euclid Pulses: \(seq.euclideanPulses)", value: $model.livePattern.tracks[tIdx].euclideanPulses, in: 0...64)
                        .font(.caption.monospacedDigit())
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, Space.sm)
                        .background(StudioSurface.colliderSandGold.opacity(0.28))
                    Stepper("Euclid Steps: \(seq.euclideanSteps)", value: $model.livePattern.tracks[tIdx].euclideanSteps, in: 1...64)
                        .font(.caption.monospacedDigit())
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, Space.sm)
                        .background(StudioSurface.colliderBlue.opacity(0.28))
                    Stepper("Rotate Offset: \(seq.euclideanOffset)", value: $model.livePattern.tracks[tIdx].euclideanOffset, in: 0...63)
                        .font(.caption.monospacedDigit())
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, Space.sm)
                        .background(StudioSurface.colliderEmerald.opacity(0.28))
                    ColliderActionTile(label: "Apply Euclidean → T\(seq.trackNumber)", tint: StudioSurface.colliderEmerald, filled: true) {
                        model.applyEuclideanToSelectedTrack()
                    }
                }
                .frame(minWidth: 240)

                VStack(spacing: 2) {
                    Stepper("Master BPM: \(Int(model.livePattern.bpm))", value: $model.livePattern.bpm, in: 60...220, step: 1)
                        .font(.caption.monospacedDigit())
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(.horizontal, Space.sm)
                        .background(StudioSurface.tileDark)
                    ColliderActionTile(label: "Steps 1–32", isActive: model.activeSequencerBar < 2) { model.activeSequencerBar = 0 }
                    ColliderActionTile(label: "Steps 33–64", isActive: model.activeSequencerBar >= 2) { model.activeSequencerBar = 2 }
                    HStack(spacing: 2) {
                        ColliderActionTile(label: "PTN GEN", tint: StudioSurface.colliderBlue, filled: true) { model.applySelectedGroove() }
                        ColliderActionTile(label: "CLR Track", tint: StudioSurface.colliderCrimson, filled: true) {
                            model.pushUndoSnapshot()
                            for i in 0..<64 { model.livePattern.tracks[tIdx].steps[i].isEnabled = false }
                        }
                    }
                }
            }
            .frame(height: 136)
            .gridProbe("ptn-controls", area: "ptn-page")
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("ptn-page", inset: Space.sm)
    }

    private func rollGroove(_ g: GroovePreset) {
        model.selectedGroove = g
        model.applySelectedGroove()
    }
}

// MARK: - SCREEN 5: Dual Scenes & Performances List + Assignment Matrix (05_scenes_perf.png)

struct ScenesWorkspaceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        VStack(spacing: Space.xs) {
            ColliderSnapshotStrip(usePatternSnapshots: false)
                .frame(maxWidth: .infinity)
                .gridProbe("scn-snaps", area: "scn-page")

            HStack(spacing: Space.sm) {
                // LEFT: SCENES LIST & CONTROLS
                VStack(spacing: Space.xs) {
                    HStack {
                        Text("SCENES (S1–S12 INSTANT LOCKS)")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(StudioSurface.colliderSandGold)
                        Spacer()
                        if let active = model.liveKit.activeSceneIndex {
                            Text("ACTIVE: S\(active + 1)")
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(StudioSurface.colliderEmerald)
                        }
                    }
                    .padding(Space.sm)
                    .background(StudioSurface.colliderUmber.opacity(0.35))

                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(model.liveKit.scenes) { pad in
                                Button {
                                    if NSEvent.modifierFlags.contains(.option) {
                                        model.liveKit.scenes[pad.padIndex].isLocked.toggle()
                                    } else {
                                        model.liveKit.activeSceneIndex = (model.liveKit.activeSceneIndex == pad.padIndex) ? nil : pad.padIndex
                                        model.selectedScenePadIndex = pad.padIndex
                                    }
                                } label: {
                                    HStack {
                                        Text("S\(pad.padIndex + 1)")
                                            .font(.caption.weight(.heavy).monospacedDigit())
                                            .foregroundStyle(StudioSurface.colliderSandGold)
                                            .frame(width: 32, alignment: .leading)
                                        Text(summaryForEntries(pad.entries))
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Spacer()
                                        if pad.isLocked {
                                            Image(systemName: "lock.fill").font(.caption2).foregroundStyle(StudioSurface.lockGold)
                                        }
                                    }
                                    .padding(.horizontal, Space.sm)
                                    .padding(.vertical, Space.xs)
                                    .background(model.liveKit.activeSceneIndex == pad.padIndex ? StudioSurface.colliderSandGold.opacity(0.22) : StudioSurface.tileDark)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)

                    HStack(spacing: 2) {
                        ColliderActionTile(label: "Randomize", tint: StudioSurface.colliderCrimson, filled: true) { model.randomizeScenes() }
                        ColliderActionTile(label: "Lock S\(model.selectedScenePadIndex + 1)", tint: StudioSurface.colliderSandGold) {
                            model.liveKit.scenes[model.selectedScenePadIndex].isLocked.toggle()
                        }
                        ColliderActionTile(label: "Clear Unlocked", tint: StudioSurface.colliderUmber, filled: true) {
                            model.pushUndoSnapshot()
                            for i in model.liveKit.scenes.indices where !model.liveKit.scenes[i].isLocked {
                                model.liveKit.scenes[i].entries = []
                            }
                        }
                    }
                    .frame(height: 32)
                }
                .background(StudioSurface.card)
                .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))

                // RIGHT: PERFORMANCES LIST, LIVE MACRO DEPTHS & COMMIT
                VStack(spacing: Space.xs) {
                    HStack {
                        Text("PERFORMANCES (P1–P12 BIPOLAR MACROS)")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(StudioSurface.colliderMagenta)
                        Spacer()
                        Text("Selected: P\(model.selectedPerfPadIndex + 1)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(Space.sm)
                    .background(StudioSurface.colliderMagenta.opacity(0.28))

                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(model.liveKit.performances) { perf in
                                HStack(spacing: Space.sm) {
                                    Button {
                                        if NSEvent.modifierFlags.contains(.option) {
                                            model.liveKit.performances[perf.padIndex].isLocked.toggle()
                                        } else {
                                            model.selectedPerfPadIndex = perf.padIndex
                                        }
                                    } label: {
                                        Text("P\(perf.padIndex + 1)")
                                            .font(.caption.weight(.heavy).monospacedDigit())
                                            .foregroundStyle(StudioSurface.colliderMagenta)
                                            .frame(width: 32, alignment: .leading)
                                    }
                                    .buttonStyle(.plain)

                                    Slider(
                                        value: Binding(
                                            get: { Double(model.liveKit.performances[perf.padIndex].depth) },
                                            set: { model.liveKit.performances[perf.padIndex].depth = Int($0.rounded()) }
                                        ),
                                        in: 0...127
                                    )
                                    .frame(width: 112)

                                    Text("\(perf.depth)")
                                        .font(.caption2.monospacedDigit())
                                        .frame(width: 28, alignment: .trailing)

                                    Text(summaryForEntries(perf.entries))
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)

                                    Spacer()
                                    if perf.isLocked {
                                        Image(systemName: "lock.fill").font(.caption2).foregroundStyle(StudioSurface.lockGold)
                                    }
                                }
                                .padding(.horizontal, Space.sm)
                                .padding(.vertical, Space.xs)
                                .background(model.selectedPerfPadIndex == perf.padIndex ? StudioSurface.colliderMagenta.opacity(0.20) : StudioSurface.tileDark)
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)

                    HStack(spacing: 2) {
                        ColliderActionTile(label: "Randomize", tint: StudioSurface.colliderCrimson, filled: true) { model.randomizePerformances() }
                        ColliderActionTile(label: "Lock P\(model.selectedPerfPadIndex + 1)", tint: StudioSurface.colliderSandGold) {
                            model.liveKit.performances[model.selectedPerfPadIndex].isLocked.toggle()
                        }
                        ColliderActionTile(label: "Commit to Kit", tint: StudioSurface.colliderEmerald, filled: true) {
                            model.commitPerformancesToKit()
                        }
                        ColliderActionTile(label: "Zero Depths", tint: StudioSurface.colliderBlue, filled: true) {
                            for i in model.liveKit.performances.indices { model.liveKit.performances[i].depth = 0 }
                        }
                    }
                    .frame(height: 32)
                }
                .background(StudioSurface.card)
                .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("scn-split-lists", area: "scn-page")
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("scn-page", inset: Space.sm)
    }

    private func summaryForEntries(_ entries: [RytmMacroEntry]) -> String {
        let valid = entries.filter(\.isAssigned)
        if valid.isEmpty { return "Unassigned — Click Randomize" }
        return valid.map { "T\($0.trackIndex + 1) \($0.destination.label) (\($0.value >= 0 ? "+\($0.value)" : "\($0.value)"))" }.joined(separator: " · ")
    }
}

// MARK: - SCREEN 6: Live-Act Banks (Patterns A–H · Kits A–H) & Dual Rytm + A4 Performer (06_banks_live.png)

struct LiveWorkspaceView: View {
    @Environment(AppModel.self) private var model
    private static let bankLetters = ["A", "B", "C", "D", "E", "F", "G", "H"]

    var body: some View {
        @Bindable var model = model

        VStack(spacing: Space.xs) {
            // UPPER BLOCK: Violet Patterns Bank A–H × 1–16 Launch Matrix
            VStack(spacing: Space.xs) {
                Text("LIVE PATTERNS (RYTM + ANALOG FOUR SYNC LAUNCH · \(model.projectA.name.uppercased()))")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(StudioSurface.colliderMagenta)

                HStack(spacing: 2) {
                    ForEach(0..<8, id: \.self) { bIdx in
                        ColliderActionTile(
                            label: Self.bankLetters[bIdx],
                            tint: StudioSurface.colliderMagenta,
                            isActive: model.activeBankA == bIdx,
                            filled: model.activeBankA == bIdx
                        ) {
                            model.activeBankA = bIdx
                        }
                    }
                }
                .frame(height: 28)

                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 2) {
                        ForEach(0..<8, id: \.self) { col in
                            let patNum = row * 8 + col
                            let slotIdx = model.activeBankA * 16 + patNum
                            let hasData = !model.projectA.slots[slotIdx].isEmpty
                            ColliderActionTile(
                                label: "\(patNum + 1)",
                                tint: hasData ? StudioSurface.colliderMagenta : StudioSurface.tileDark,
                                isActive: model.selectedSlotA == slotIdx,
                                filled: model.selectedSlotA == slotIdx
                            ) {
                                model.selectedSlotA = slotIdx
                                if hasData {
                                    model.loadSlotFromProject(isProjectA: true, slotIndex: slotIdx)
                                } else {
                                    model.storeLiveIntoProjectSlot(isProjectA: true, slotIndex: slotIdx)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .padding(Space.sm)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StudioSurface.colliderMagenta.opacity(0.10))
            .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))
            .gridProbe("live-patterns-bank", area: "live-page")

            // MIDDLE BLOCK: Dual Rig Live Synth/Kit Matrix (Rytm Kits + Analog Four Flavors)
            HStack(spacing: Space.xs) {
                VStack(spacing: Space.xs) {
                    Text("RYTM KITS IN SET (\(model.projectA.rytmKits.count))")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(StudioSurface.colliderSandGold)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 4), spacing: 2) {
                        ForEach(Array(model.projectA.rytmKits.prefix(8).enumerated()), id: \.element.id) { _, kit in
                            ColliderActionTile(
                                label: kit.name,
                                tint: StudioSurface.colliderUmber,
                                isActive: model.liveKit.id == kit.id,
                                filled: model.liveKit.id == kit.id
                            ) {
                                model.pushUndoSnapshot()
                                model.liveKit = kit
                            }
                            .frame(height: 36)
                        }
                    }
                }
                .padding(Space.sm)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(StudioSurface.colliderUmber.opacity(0.14))
                .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))

                VStack(spacing: Space.xs) {
                    Text("ANALOG FOUR LIVE SYNTH DECK (\(model.musicalRoot.label) \(model.musicalScale.rawValue))")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(StudioSurface.colliderCyan)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
                        ForEach(A4Flavor.allCases) { flv in
                            ColliderActionTile(
                                label: flv.rawValue,
                                tint: StudioSurface.colliderBlue,
                                isActive: model.selectedA4Flavor == flv,
                                filled: model.selectedA4Flavor == flv
                            ) {
                                model.rollA4Flavor(flv)
                            }
                            .frame(height: 36)
                        }
                    }
                }
                .padding(Space.sm)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(StudioSurface.colliderBlue.opacity(0.12))
                .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("live-dual-kits", area: "live-page")

            // LOWER LIVE PERFORMANCE CONSOLE (Solo / Mute / Trigger Pads 1..12 + Violet Macro Bars + COMMIT Ribbon)
            VStack(spacing: 2) {
                HStack(spacing: 2) {
                    ForEach(model.liveKit.tracks) { t in
                        let idx = t.trackNumber - 1
                        VStack(spacing: 2) {
                            ColliderActionTile(label: "S", tint: StudioSurface.colliderSandGold, filled: t.isSoloed) {
                                model.liveKit.tracks[idx].isSoloed.toggle()
                            }
                            .frame(height: 24)

                            ColliderActionTile(label: "M", tint: StudioSurface.colliderEmerald, filled: !t.isMuted) {
                                model.liveKit.tracks[idx].isMuted.toggle()
                            }
                            .frame(height: 24)

                            ColliderGlowPad(
                                title: "\(t.trackNumber)",
                                subtitle: t.role.code,
                                glowColor: StudioSurface.colliderSlate,
                                isSelected: model.selectedTrackNumber == t.trackNumber
                            ) {
                                model.triggerTrackPad(t.trackNumber)
                            }
                            .frame(height: 44)

                            // Violet Perf Macro Value Tile
                            let pDepth = model.liveKit.performances[idx].depth
                            Button {
                                model.liveKit.performances[idx].depth = (pDepth + 32) % 128
                            } label: {
                                Text("\(pDepth)")
                                    .font(.caption2.monospacedDigit().weight(.bold))
                                    .frame(maxWidth: .infinity, minHeight: 28)
                                    .background(StudioSurface.colliderMagenta.opacity(0.18 + Double(pDepth) / 200.0))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Full-width COMMIT + Song Super-Macro Slider
                HStack(spacing: Space.xs) {
                    ColliderActionTile(label: "COMMIT", tint: StudioSurface.colliderCrimson, filled: true) {
                        model.commitPerformancesToKit()
                    }
                    .frame(width: 84, height: 32)

                    Slider(
                        value: Binding(
                            get: { model.songMacroValue },
                            set: { v in
                                model.songMacroValue = v
                                let scaled = Int((v * 127.0).rounded())
                                for i in 0..<4 { model.liveKit.performances[i].depth = scaled }
                                model.scrubMorph(to: v)
                            }
                        ),
                        in: 0...1
                    )
                    .padding(.horizontal, Space.sm)
                    .frame(height: 32)
                    .background(StudioSurface.colliderMagenta.opacity(0.28))

                    Text("SUPER-MACRO \(Int((model.songMacroValue * 100).rounded()))%")
                        .font(.caption2.monospacedDigit().weight(.heavy))
                        .padding(.horizontal, Space.sm)
                }
            }
            .frame(height: 164)
            .gridProbe("live-bottom-console", area: "live-page")
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("live-page", inset: Space.sm)
    }
}

// MARK: - SCREEN 7: Elektron Cross-Project Librarian (Project A ↔ Project B Slot/Kit/Pattern Drag & Transfer)

struct ProjectsWorkspaceView: View {
    @Environment(AppModel.self) private var model
    private static let bankLetters = ["A", "B", "C", "D", "E", "F", "G", "H"]

    var body: some View {
        @Bindable var model = model

        HStack(spacing: Space.sm) {
            // LEFT: PROJECT A
            projectPane(
                project: $model.projectA,
                activeBank: $model.activeBankA,
                selectedSlot: $model.selectedSlotA,
                isProjectA: true,
                accent: StudioSurface.colliderEmerald
            )
            .gridProbe("proj-pane-a", area: "proj-page", edge: nil)

            // CENTER: SMART TRANSFER BRIDGE (Copy / Move Pattern + Linked Rytm & A4 Kits!)
            VStack(spacing: Space.sm) {
                Text("TRANSFER")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(StudioSurface.colliderSandGold)

                ColliderActionTile(
                    label: "Copy \(ProjectSlotItem.slotCode(for: model.selectedSlotA)) → \(ProjectSlotItem.slotCode(for: model.selectedSlotB))",
                    tint: StudioSurface.colliderEmerald,
                    filled: true
                ) {
                    model.transferProjectSlotAtoB(move: false)
                }
                .frame(height: 40)

                ColliderActionTile(
                    label: "Move \(ProjectSlotItem.slotCode(for: model.selectedSlotA)) → \(ProjectSlotItem.slotCode(for: model.selectedSlotB))",
                    tint: StudioSurface.colliderUmber,
                    filled: true
                ) {
                    model.transferProjectSlotAtoB(move: true)
                }
                .frame(height: 36)

                Divider()

                ColliderActionTile(
                    label: "← Copy \(ProjectSlotItem.slotCode(for: model.selectedSlotB)) to \(ProjectSlotItem.slotCode(for: model.selectedSlotA))",
                    tint: StudioSurface.colliderBlue,
                    filled: true
                ) {
                    model.transferProjectSlotBtoA(move: false)
                }
                .frame(height: 40)

                ColliderActionTile(
                    label: "← Move \(ProjectSlotItem.slotCode(for: model.selectedSlotB)) to \(ProjectSlotItem.slotCode(for: model.selectedSlotA))",
                    tint: StudioSurface.colliderCrimson,
                    filled: true
                ) {
                    model.transferProjectSlotBtoA(move: true)
                }
                .frame(height: 36)

                Divider()

                ColliderActionTile(label: "Save Live → A", tint: StudioSurface.colliderSandGold) {
                    model.storeLiveIntoProjectSlot(isProjectA: true, slotIndex: model.selectedSlotA)
                }
                .frame(height: 32)

                ColliderActionTile(label: "Load A → Live", tint: StudioSurface.colliderCyan) {
                    model.loadSlotFromProject(isProjectA: true, slotIndex: model.selectedSlotA)
                }
                .frame(height: 32)

                Spacer()

                Text("Auto-copies linked Rytm & A4 Kits without breaking shared slots.")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(Space.xs)
            .frame(width: 148)
            .frame(maxHeight: .infinity)
            .background(StudioSurface.card)
            .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))

            // RIGHT: PROJECT B
            projectPane(
                project: $model.projectB,
                activeBank: $model.activeBankB,
                selectedSlot: $model.selectedSlotB,
                isProjectA: false,
                accent: StudioSurface.colliderBlue
            )
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("proj-page", inset: Space.sm)
    }

    private func projectPane(
        project: Binding<ElektronProject>,
        activeBank: Binding<Int>,
        selectedSlot: Binding<Int>,
        isProjectA: Bool,
        accent: Color
    ) -> some View {
        let proj = project.wrappedValue

        return VStack(alignment: .leading, spacing: Space.xs) {
            HStack {
                TextField("Project Name", text: project.name)
                    .textFieldStyle(.plain)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(accent)

                Spacer()

                Button("Import…") {
                    FilePanels.importProjectFile(into: model, targetIsA: isProjectA)
                }
                .controlSize(.mini)

                Button("Export .syx") {
                    FilePanels.exportProjectFile(proj, asSysEx: true, model: model)
                }
                .controlSize(.mini)

                Button("Export .proj") {
                    FilePanels.exportProjectFile(proj, asSysEx: false, model: model)
                }
                .controlSize(.mini)
            }
            .padding(Space.sm)
            .background(StudioSurface.cardHeader)

            // Bank A..H Tabs
            HStack(spacing: 2) {
                ForEach(0..<8, id: \.self) { bIdx in
                    ColliderActionTile(
                        label: "Bank \(Self.bankLetters[bIdx])",
                        tint: accent,
                        isActive: activeBank.wrappedValue == bIdx,
                        filled: activeBank.wrappedValue == bIdx
                    ) {
                        activeBank.wrappedValue = bIdx
                    }
                }
            }
            .frame(height: 28)

            // 4×4 Pattern Slot Grid for Active Bank (e.g. A01..A16)
            VStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { r in
                    HStack(spacing: 2) {
                        ForEach(0..<4, id: \.self) { c in
                            let sIdx = activeBank.wrappedValue * 16 + r * 4 + c
                            let slot = proj.slots[sIdx]
                            let kitName = proj.rytmKit(for: slot)?.name ?? "—"
                            ColliderGlowPad(
                                title: slot.code,
                                subtitle: slot.isEmpty ? "Empty" : kitName,
                                topBadge: slot.a4Pattern != nil ? "RYTM+A4" : (slot.rytmPattern != nil ? "RYTM" : ""),
                                glowColor: slot.isEmpty ? StudioSurface.colliderSlate : accent,
                                isSelected: selectedSlot.wrappedValue == sIdx,
                                isDimmed: slot.isEmpty
                            ) {
                                selectedSlot.wrappedValue = sIdx
                                if NSEvent.modifierFlags.contains(.option) && !slot.isEmpty {
                                    model.loadSlotFromProject(isProjectA: isProjectA, slotIndex: sIdx)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Project Kits & Sound Pool Summary Footer
            HStack {
                Text("Rytm Kits: \(proj.rytmKits.count)")
                Spacer()
                Text("A4 Kits: \(proj.a4Kits.count)")
                Spacer()
                Text("Sound Pool: \(proj.soundPool.count)")
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
            .padding(Space.sm)
            .background(StudioSurface.cardHeader)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.card)
        .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))
    }
}
