import SwiftData
import AVFoundation
import SwiftUI
import PulsrackKit

// MARK: - SCREEN 1: Authentic Pulsrack Kit & 6-Block Watermark Dial Matrix (01_kit.png)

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
            SnapshotStrip(usePatternSnapshots: false)
                .frame(maxWidth: .infinity)
                .gridProbe("kit-snap-strip", area: "kit-page")

            // BOTTOM HALF: 3×2 Simultaneous Watermark 8-Dial Blocks (TRG · BDHD · SMP / FLT · AMP · LFO)
            HStack(spacing: Space.xs) {
                bottomSixBlockMatrix
                    .environment(\.fineDials, model.fineDials)
                    .environment(\.lockDialsOnClick, model.lockDialsOnClick)
                dialRail
            }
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
                                .font(.studioSmall.weight(.heavy))
                                .foregroundStyle(on ? StudioSurface.amber : .secondary)
                            Rectangle()
                                .fill(on ? StudioSurface.amber : Color.clear)
                                .frame(width: 28, height: 2)
                        }
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text(model.statusMessage)
                    .font(.system(size: 11).monospaced())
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
                    StudioTile(
                        label: mode.title,
                        tint: StudioSurface.slate,
                        isActive: model.hardwarePadMode == mode
                    ) {
                        model.hardwarePadMode = mode
                    }
                }
            }
            .frame(width: 48)

                // Analog Rytm 4×3 Radial-Glow Emerald Drum Pads
                VStack(spacing: 2) {
                    ForEach(Array(Self.physicalRows.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 2) {
                            ForEach(row, id: \.self) { padNum in
                                let track = model.liveKit.tracks[padNum - 1]
                                StudioPad(
                                    title: track.machine.shortCode,
                                    subtitle: track.role.code,
                                    topBadge: "\(padNum)",
                                    glowColor: StudioSurface.green,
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func handlePadPress(_ padNum: Int) {
        let idx = padNum - 1
        let flags = NSEvent.modifierFlags
        if model.hardwarePadMode == .engine {
            model.selectedTrackNumber = padNum
            cycleMachine(for: model.liveKit.tracks[idx])
        } else if model.hardwarePadMode == .lock {
            model.toggleTrackLock(padNum)
        } else if model.hardwarePadMode == .mute || flags.contains(.shift) {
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

    private var moreMenu: some View {
        Menu("Mehr…") {
            Button("Sparkle") { rollFlavor(.sparkle) }
            Button("Dirty") { rollFlavor(.dirty) }
            Divider()
            Button("SY Raw") { quickMachine(.syRaw) }
            Button("SY Chip") { quickMachine(.syChip) }
            Button("SY Dual VCO") { quickMachine(.syDualVCO) }
            Button("BD Acoustic") { quickMachine(.bdAcoustic) }
            Button("HH Lab auf Spur 9") { model.setMachine(.hhLab, forTrack: 9) }
            Divider()
            Button("Analog Four: Acid 303") { model.rollA4Flavor(.acid303) }
            Button("Analog Four: Dub Chords") { model.rollA4Flavor(.dubChord) }
            Button("Dilla-Humanize fürs Pattern") { model.humanizePattern() }
            Divider()
            Button("Scenes würfeln") { model.randomizeScenes() }
            Button("Performances würfeln") { model.randomizePerformances() }
            Button("Performances übernehmen") { model.commitPerformancesToKit() }
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .font(.studioSmall.weight(.bold))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.tileDark)
    }

    /// Switches that change how the dials below behave.
    private var dialRail: some View {
        @Bindable var model = model
        let focus = model.selectedParam
        return VStack(spacing: 2) {
            StudioTile(label: "Alle", isActive: model.allTracksLink) { model.allTracksLink.toggle() }
                .help("Ein Regler bewegt denselben auf allen offenen Spuren")
            StudioTile(label: "PL", tint: StudioSurface.lockGold, isActive: model.lockDialsOnClick) { model.lockDialsOnClick.toggle() }
                .help("Klick auf einen Regler sperrt oder entsperrt ihn")
            StudioTile(label: "Fein", tint: StudioSurface.red, isActive: model.fineDials) { model.fineDials.toggle() }
                .help("Regler bewegen sich in kleinen Schritten")
            StudioTile(label: "Seite") {
                if let focus { model.togglePageLock(trackNumber: focus.trackNumber, pageKind: focus.pageKind) }
            }
            .help("Seite des gewählten Reglers sperren oder entsperren")
            StudioTile(label: "UL", tint: StudioSurface.clay) {
                model.replaceKit(KitTools.unlockAll(track: model.selectedTrackNumber - 1, in: model.liveKit), "T\(model.selectedTrackNumber) entsperren")
            }
            .help("Alle Sperren der gewählten Spur entfernen")
        }
        .frame(width: 48)
    }

    private var rightScopeAndActionMatrix: some View {
        HStack(spacing: 2) {
            VStack(spacing: 2) {
                // Upper 2-row Metallic Scope Matrix: [TRG][SYN][SMP][TRK][KIT] / [FLT][AMP][LFO][MIXER][MFX]
                HStack(spacing: 2) {
                    StudioTile(label: "TRG", isActive: model.activeHardwarePage == .trig) { model.activeHardwarePage = .trig; model.kitSubTab = .trk }
                    StudioTile(label: "SYN", isActive: model.activeHardwarePage == .synth) { model.activeHardwarePage = .synth; model.kitSubTab = .trk }
                    StudioTile(label: "SMP", isActive: model.activeHardwarePage == .sample) { model.activeHardwarePage = .sample; model.kitSubTab = .trk }
                    StudioTile(label: "TRK", tint: StudioSurface.amber, isActive: model.kitSubTab == .trk) { model.kitSubTab = .trk }
                    StudioTile(label: "KIT", tint: StudioSurface.amber, isActive: model.allTracksLink) { model.allTracksLink.toggle() }
                }
                .frame(height: 36)

                HStack(spacing: 2) {
                    StudioTile(label: "FLT", isActive: model.activeHardwarePage == .filter) { model.activeHardwarePage = .filter; model.kitSubTab = .trk }
                    StudioTile(label: "AMP", isActive: model.activeHardwarePage == .amp) { model.activeHardwarePage = .amp; model.kitSubTab = .trk }
                    StudioTile(label: "LFO", isActive: model.activeHardwarePage == .lfo) { model.activeHardwarePage = .lfo; model.kitSubTab = .trk }
                    StudioTile(label: "MIXER", tint: StudioSurface.amber) { model.sidebar = .mixer }
                    StudioTile(label: "MFX", tint: StudioSurface.amber, isActive: model.kitSubTab == .mfx) { model.kitSubTab = .mfx }
                }
                .frame(height: 36)

                // Five rows of sound-design actions, then a row for the rarer ones
                HStack(spacing: 2) {
                    StudioTile(label: "Klassisch") { quickMachine(.bdClassic) }
                    StudioTile(label: "Hart") { quickMachine(.bdHard) }
                    StudioTile(label: "FM") { quickMachine(.bdFM) }
                    StudioTile(label: "Tonal", isActive: model.selectedFlavor == .tonal) { rollFlavor(.tonal) }
                    StudioTile(label: "Rauschen") { quickMachine(.utNoise) }
                    StudioTile(label: "Puls") { quickMachine(.utImpulse) }
                    StudioTile(label: "Sample") { model.runTrackTool(.sample, "Sample") }
                }
                HStack(spacing: 2) {
                    StudioTile(label: "Snap", isActive: model.selectedFlavor == .snap) { rollFlavor(.snap) }
                    StudioTile(label: "Hybrid") { model.runTrackTool(.hybrid, "Hybrid") }
                    StudioTile(label: "808") { quickMachine(.bdSilky) }
                    StudioTile(label: "Subs", isActive: model.selectedFlavor == .subs) { rollFlavor(.subs) }
                    StudioTile(label: "Rings") { model.runKitTool(.rings, "Rings") }
                    StudioTile(label: "Natürlich") { model.runKitTool(.natural, "Natural") }
                    StudioTile(label: "Kicks") { model.runKitTool(.kicks, "Kicks") }
                }
                HStack(spacing: 2) {
                    StudioTile(label: "Norm") { model.runKitTool(.normalize, "Normalize") }
                    StudioTile(label: "Dunkel", isActive: model.selectedFlavor == .dark) { rollFlavor(.dark) }
                    StudioTile(label: "Ping") { model.runKitTool(.ping, "Ping") }
                    StudioTile(label: "Zerhackt") { model.runKitTool(.cutUp, "Cut Up") }
                    StudioTile(label: "Straffer") { nudgeAllDecays(-14) }
                    StudioTile(label: "Lockerer") { nudgeAllDecays(14) }
                    StudioTile(label: "Luftig") { model.runKitTool(.fluff, "Fluff") }
                }
                HStack(spacing: 2) {
                    StudioTile(label: "Bias ↓") { model.runKitTool(.biasDown, "Bias runter") }
                    StudioTile(label: "Bias ↑") { model.runKitTool(.biasUp, "Bias hoch") }
                    StudioTile(label: "FX ↓", tint: StudioSurface.cyan) { nudgeSends(-12) }
                    StudioTile(label: "FX ↑", tint: StudioSurface.cyan) { nudgeSends(12) }
                    StudioTile(label: "Pan LFO") { model.runKitTool(.panLFO, "Pan LFO") }
                    StudioTile(label: "Vol LFO") { model.runKitTool(.volumeLFO, "Lautstärke-LFO") }
                    StudioTile(label: "SYN LFO") { model.runKitTool(.synthLFO, "Synth-LFO") }
                }
                HStack(spacing: 2) {
                    StudioTile(label: "Mono") { model.runKitTool(.mono, "Mono") }
                    StudioTile(label: "Rückwärts") { model.runKitTool(.reverse, "Samples umkehren") }
                    StudioTile(label: "Umstimmen") {
                        model.runKitTool(.retune(root: model.musicalRoot.rawValue, intervals: model.musicalScale.intervals), "Auf \(model.musicalRoot.label) \(model.musicalScale.rawValue) stimmen")
                    }
                    StudioTile(label: "SCN leer") { model.runKitTool(.noScenes, "Scenes leeren") }
                    StudioTile(label: "PRF leer") { model.runKitTool(.noPerformances, "Performances leeren") }
                    StudioTile(label: "RND Eng", isActive: model.flavorChangesMachines) { model.flavorChangesMachines.toggle() }
                    moreMenu
                }

                // Bottom Colored Action Strip: [MUTES] [LOCK] [UNLOCK] [SNAPS] [KIT GEN] [PTN GEN]
                HStack(spacing: 2) {
                    StudioTile(label: "MUTES", tint: StudioSurface.green, filled: true) {
                        for i in model.liveKit.tracks.indices { model.liveKit.tracks[i].isMuted = false }
                    }
                    StudioTile(label: "SPERREN", tint: StudioSurface.red, filled: true) {
                        model.liveKit.tracks[model.selectedTrackNumber - 1].isLocked = true
                    }
                    StudioTile(label: "ENTSPERREN", tint: StudioSurface.red, filled: true) {
                        for i in model.liveKit.tracks.indices { model.liveKit.tracks[i].isLocked = false }
                    }
                    StudioTile(label: "SNAPS", tint: StudioSurface.amber, filled: true) {
                        model.captureSnapshot(slot: model.liveBank.slotA)
                    }
                    StudioTile(label: "KIT GEN", tint: StudioSurface.clay, filled: true) {
                        model.rollSelectedFlavor()
                    }
                    StudioTile(label: "PTN GEN", tint: StudioSurface.blue, filled: true) {
                        model.applySelectedGroove()
                    }
                }
                .frame(height: 28)
            }

            // Far-right vertical rail: Rand, Morph, Save, All
            VStack(spacing: 2) {
                StudioTile(label: "Zufall", tint: StudioSurface.red) { model.rollSelectedFlavor() }
                StudioTile(label: "Morph", tint: StudioSurface.cyan) { model.scrubMorph(to: 0.5) }
                StudioTile(label: "Reset", tint: StudioSurface.amber) { model.runTrackTool(.reset, "Reset") }
                StudioTile(label: "Alle", isActive: model.allTracksLink) { model.allTracksLink.toggle() }
            }
            .frame(width: 48)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var bottomSixBlockMatrix: some View {
        if model.kitSubTab == .mfx {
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

    private func dialBlock(
        watermark: String,
        page: RytmPage,
        trackNumber: Int,
        locked: Bool,
        selID: String?,
        headerTitle: String? = nil,
        onHeader: (() -> Void)? = nil
    ) -> some View {
        DialBlock(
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
        .environment(\.dialMachine, (1...12).contains(trackNumber) ? model.liveKit.tracks[trackNumber - 1].machine : nil)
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

    /// The main output's level beside the channels.
    private var mainMeter: some View {
        VStack(spacing: Space.xs) {
            Text("SUM").font(.studioSmall.weight(.bold))
            VUMeter(signal: model.mainSignal, name: "Summensignal")
                .frame(maxHeight: .infinity)
        }
        .padding(.vertical, Space.sm)
        .frame(width: 40)
        .frame(maxHeight: .infinity)
        .background(StudioSurface.card, in: RoundedRectangle(cornerRadius: Radius.xs))
    }

    var body: some View {
        @Bindable var model = model

        VStack(spacing: Space.xs) {
            HStack(spacing: Space.sm) {
                Picker("Audio-Eingang", selection: Binding(
                    get: { model.recorder.deviceID ?? 0 },
                    set: { model.recorder.select($0) }
                )) {
                    ForEach(model.recorder.devices) { device in
                        Text("\(device.name) (\(device.channelNames.count) Kanäle)").tag(device.id)
                    }
                }
                .frame(maxWidth: 320)
                .disabled(model.recorder.isRecording)
                Button("Eingänge suchen", systemImage: "arrow.clockwise") {
                    Task {
                        model.recorder.refresh()
                        await model.recorder.startMonitoring()
                    }
                }
                    .labelStyle(.iconOnly)
                    .disabled(model.recorder.isRecording)
                Text(model.recorder.isMonitoring && !model.recorder.lanes.contains(where: { !AutoMix.tracks(inLane: $0.name).isEmpty })
                     ? "SUM zeigt den Eingang. Einzelspuren brauchen Overbridge-Audio."
                     : model.recorder.message)
                    .font(.studioSmall)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .gridProbe("mixer-input", area: "mixer-page")

            // TOP HALF: 12 Crimson-to-Cyan Gradient Level Columns
            HStack(spacing: 2) {
                ForEach(model.liveKit.tracks) { track in
                    let idx = track.trackNumber - 1
                    let amp = track.sound.ampPage
                    MixerStrip(
                        indexLabel: "\(track.trackNumber)",
                        roleCode: track.role.code,
                        level: track.level,
                        signal: model.trackSignal(track.trackNumber),
                        pan: amp[short: "PAN"],
                        delaySend: amp[short: "DEL"],
                        reverbSend: amp[short: "REV"],
                        isMuted: track.isMuted,
                        isSoloed: track.isSoloed,
                        onToggleSolo: { model.liveKit.tracks[idx].isSoloed.toggle() },
                        onLevelChange: { v in if !model.levelsLocked { model.setTrackLevel(track.trackNumber, v) } },
                        onKnobChange: { short, value in
                            guard let index = amp.parameters.firstIndex(where: { $0.shortName == short }),
                                  !track.isLocked, !model.liveKit.isLocked, !amp.isLocked, !amp.parameters[index].isLocked else { return }
                            model.updateParameter(trackNumber: track.trackNumber, pageKind: .amp, paramIndex: index, newValue: value)
                        },
                        onToggleMute: { model.liveKit.tracks[idx].isMuted.toggle() }
                    )
                }
            }
            .padding(.trailing, 44)
            .overlay(alignment: .trailing) { mainMeter }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gridProbe("mixer-bars", area: "mixer-page")

            // BOTTOM HALF: Filter Mode Rail + 3 Giant Watermark XY Pads (Filter · Drive · FX) + Mixer Actions
            HStack(spacing: Space.xs) {
                VStack(spacing: 2) {
                    ForEach(Array(Self.filterModes.enumerated()), id: \.offset) { modeIdx, name in
                        let currentMode = model.selectedTrack.sound.filterPage[short: "TYP"]?.value ?? 0
                        StudioTile(label: name, isActive: currentMode == modeIdx) {
                            model.updateParameter(trackNumber: model.selectedTrackNumber, pageKind: .filter, paramIndex: 6, newValue: modeIdx)
                        }
                    }
                }
                .frame(width: 40)

                XYPad(
                    watermarkTitle: "Filter",
                    xLegend: "FREQ",
                    yLegend: "RES",
                    puckColor: StudioSurface.amber,
                    xNormalized: $model.xyFilterX,
                    yNormalized: $model.xyFilterY,
                    onChanged: { x, y in model.applyXYFilter(x: x, y: y) }
                )

                XYPad(
                    watermarkTitle: "Drive",
                    xLegend: "OVERDRIVE",
                    yLegend: "DISTORT",
                    puckColor: StudioSurface.violet,
                    xNormalized: $model.xyDriveX,
                    yNormalized: $model.xyDriveY,
                    onChanged: { x, y in model.applyXYDrive(x: x, y: y) }
                )

                XYPad(
                    watermarkTitle: "FX",
                    xLegend: "DELAY",
                    yLegend: "REVERB",
                    puckColor: StudioSurface.cyan,
                    xNormalized: $model.xyFXX,
                    yNormalized: $model.xyFXY,
                    onChanged: { x, y in model.applyXYFX(x: x, y: y) }
                )

                VStack(spacing: 2) {
                    StudioTile(label: "ALL", isActive: model.allTracksLink) { model.allTracksLink.toggle() }
                    StudioTile(label: "VU-Meter", tint: StudioSurface.cyan, isActive: model.recorder.isMonitoring) { model.toggleMeters() }
                    StudioTile(label: "Auto-Mix…", tint: StudioSurface.green, filled: true) {
                        if model.levelsLocked { model.statusMessage = "Pegel sind gesperrt" } else { model.showAutoMix = true }
                    }
                    StudioTile(label: "Mix würfeln", tint: StudioSurface.red, filled: true) {
                        guard !model.levelsLocked else { model.statusMessage = "Pegel sind gesperrt"; return }
                        model.pushUndoSnapshot()
                        for i in model.liveKit.tracks.indices where !model.liveKit.tracks[i].isLocked {
                            model.liveKit.tracks[i].level = Int.random(in: 72...120)
                        }
                    }
                    StudioTile(label: "Mix morphen", tint: StudioSurface.blue, filled: true) {
                        model.scrubMorph(to: 0.5)
                    }
                    StudioTile(label: "Mix zurücksetzen", tint: StudioSurface.clay, filled: true) {
                        model.pushUndoSnapshot()
                        for i in model.liveKit.tracks.indices {
                            if !model.levelsLocked { model.liveKit.tracks[i].level = 110 }
                            model.liveKit.tracks[i].isMuted = false
                            model.liveKit.tracks[i].isSoloed = false
                        }
                    }
                    StudioTile(label: "Pegel sperren", tint: StudioSurface.lockGold, isActive: model.levelsLocked) {
                        model.levelsLocked.toggle()
                    }
                    StudioTile(label: "ALLE AN") {
                        for i in model.liveKit.tracks.indices { model.liveKit.tracks[i].isMuted = false }
                    }
                }
                .frame(width: 108)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 256)
            .gridProbe("mixer-xy-row", area: "mixer-page")

            // Bottom T1..T12 Selector Strip
            HStack(spacing: 2) {
                StudioTile(label: "Sounds", tint: StudioSurface.red, filled: true) {
                    model.sidebar = .kit
                }
                .frame(width: 68)

                ForEach(1...12, id: \.self) { tNum in
                    StudioTile(
                        label: "T\(tNum)",
                        tint: StudioSurface.amber,
                        isActive: model.selectedTrackNumber == tNum,
                        filled: model.selectedTrackNumber == tNum
                    ) {
                        model.triggerTrackPad(tNum)
                    }
                }

                Button("Widerrufen", systemImage: "arrow.uturn.backward") { model.undo() }.labelStyle(.iconOnly).font(.studioSmall.weight(.heavy)).frame(width: 52).buttonStyle(.plain).help("Widerrufen (⌘Z)")
                Button("Wiederholen", systemImage: "arrow.uturn.forward") { model.redo() }.labelStyle(.iconOnly).font(.studioSmall.weight(.heavy)).frame(width: 52).buttonStyle(.plain).help("Wiederholen (⇧⌘Z)")
            }
            .frame(height: 28)
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            guard !Store.isOverridden else { return }
            model.recorder.refresh()
            await model.recorder.startMonitoring()
        }
        .onDisappear { if !model.showAutoMix { model.recorder.stopMonitoring() } }
        .gridArea("mixer-page", inset: Space.sm)
    }
}

// MARK: - SCREEN 3: 5-Row Radial-Glow Chromatic Pad Matrix (03_chromatic.png)

struct ChromaticWorkspaceView: View {
    @Environment(AppModel.self) private var model

    private static let rowColors: [Color] = [
        StudioSurface.amber,
        StudioSurface.green,
        StudioSurface.violet,
        StudioSurface.blue,
        StudioSurface.slate,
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
                            StudioPad(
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
                    StudioTile(
                        label: "\(tNum) · \(model.liveKit.tracks[tNum - 1].role.code)",
                        tint: StudioSurface.amber,
                        isActive: sel,
                        filled: sel
                    ) {
                        model.selectedTrackNumber = tNum
                    }
                }
            }
            .frame(height: 36)
            .gridProbe("chrom-tracks", area: "chrom-page")

            Toggle("Filterfrequenz folgt der Note (\(model.musicalRoot.label) \(model.musicalScale.rawValue))", isOn: $model.filterFollowsNote)
                .toggleStyle(.checkbox)
                .font(.studio)
                .foregroundStyle(.secondary)
                .frame(height: 24)
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("chrom-page", inset: Space.sm)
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
                accent: StudioSurface.green
            )
            .gridProbe("proj-pane-a", area: "proj-page", edge: nil)

            // CENTER: SMART TRANSFER BRIDGE (Copy / Move Pattern + Linked Rytm & A4 Kits!)
            VStack(spacing: Space.sm) {
                Text("ÜBERTRAGEN")
                    .font(.studio.weight(.heavy))
                    .foregroundStyle(StudioSurface.amber)

                StudioTile(
                    label: "\(ProjectSlotItem.slotCode(for: model.selectedSlotA)) → \(ProjectSlotItem.slotCode(for: model.selectedSlotB)) kopieren",
                    tint: StudioSurface.green,
                    filled: true
                ) {
                    model.transferProjectSlotAtoB(move: false)
                }
                .frame(height: 40)

                StudioTile(
                    label: "\(ProjectSlotItem.slotCode(for: model.selectedSlotA)) → \(ProjectSlotItem.slotCode(for: model.selectedSlotB)) verschieben",
                    tint: StudioSurface.clay,
                    filled: true
                ) {
                    model.transferProjectSlotAtoB(move: true)
                }
                .frame(height: 36)

                Divider()

                StudioTile(
                    label: "← \(ProjectSlotItem.slotCode(for: model.selectedSlotB)) nach \(ProjectSlotItem.slotCode(for: model.selectedSlotA)) kopieren",
                    tint: StudioSurface.blue,
                    filled: true
                ) {
                    model.transferProjectSlotBtoA(move: false)
                }
                .frame(height: 40)

                StudioTile(
                    label: "← \(ProjectSlotItem.slotCode(for: model.selectedSlotB)) nach \(ProjectSlotItem.slotCode(for: model.selectedSlotA)) verschieben",
                    tint: StudioSurface.red,
                    filled: true
                ) {
                    model.transferProjectSlotBtoA(move: true)
                }
                .frame(height: 36)

                Divider()

                StudioTile(label: "Live → A speichern", tint: StudioSurface.amber) {
                    model.storeLiveIntoProjectSlot(isProjectA: true, slotIndex: model.selectedSlotA)
                }
                .frame(height: 32)

                StudioTile(label: "A → Live laden", tint: StudioSurface.cyan) {
                    model.loadSlotFromProject(isProjectA: true, slotIndex: model.selectedSlotA)
                }
                .frame(height: 32)

                Spacer()

                Text("Verknüpfte Rytm- und A4-Kits werden mitkopiert, ohne geteilte Plätze zu zerstören.")
                    .font(.system(size: 11))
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
                accent: StudioSurface.blue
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
                TextField("Projektname", text: project.name)
                    .textFieldStyle(.plain)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(accent)

                Spacer()

                Button("Importieren…") {
                    FilePanels.importProjectFile(into: model, targetIsA: isProjectA)
                }
                .controlSize(.mini)

                Button("Paket exportieren") {
                    FilePanels.exportProjectFile(proj, asSysEx: true, model: model)
                }
                .controlSize(.mini)

                Button(".proj exportieren") {
                    FilePanels.exportProjectFile(proj, asSysEx: false, model: model)
                }
                .controlSize(.mini)
            }
            .padding(Space.sm)
            .background(StudioSurface.cardHeader)

            // Bank A..H Tabs
            HStack(spacing: 2) {
                ForEach(0..<8, id: \.self) { bIdx in
                    StudioTile(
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
                            StudioPad(
                                title: slot.code,
                                subtitle: slot.isEmpty ? "Leer" : kitName,
                                topBadge: slot.a4Pattern != nil ? "RYTM+A4" : (slot.rytmPattern != nil ? "RYTM" : ""),
                                glowColor: slot.isEmpty ? StudioSurface.slate : accent,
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
            .font(.studioSmall.monospacedDigit())
            .foregroundStyle(.secondary)
            .padding(Space.sm)
            .background(StudioSurface.cardHeader)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.card)
        .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))
    }
}
