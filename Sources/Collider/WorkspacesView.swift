import SwiftData
import SwiftUI
import ColliderKit

// MARK: - 1. Primary Hardware Synth Deck (⌘1: OLED + 4×2 A–H Encoders + Page Keys + Collider Generators)

struct KitWorkspaceView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            RytmOLEDAndEncodersModule()
                .frame(maxWidth: .infinity, alignment: .leading)
                .gridProbe("kit-oled-encoders", area: "kit-deck")

            RytmColliderQuickDeck()
                .frame(maxWidth: .infinity, alignment: .leading)
                .gridProbe("kit-generators", area: "kit-deck")
        }
        .gridArea("kit-deck", inset: 0)
    }
}

// MARK: - 2. Extended Pattern & Step P-Lock Deck (⌘2)

struct PatternWorkspaceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let tIdx = RytmParameter.clamp(model.selectedTrackNumber - 1, min: 0, max: 11)
        let sIdx = RytmParameter.clamp(model.selectedStepIndex, min: 0, max: 63)

        VStack(alignment: .leading, spacing: Space.lg) {
            // 12-Track 16-Step Matrix
            VStack(alignment: .leading, spacing: Space.sm) {
                HStack {
                    Text("12-TRACK PATTERN MATRIX · \(model.livePattern.name)")
                        .font(.caption.weight(.bold))
                    Spacer()
                    Stepper("BPM \(Int(model.livePattern.bpm))", value: $model.livePattern.bpm, in: 60...220, step: 1)
                        .controlSize(.small)
                        .font(.caption.monospacedDigit())
                    Toggle("Lock T\(model.selectedTrackNumber) Sequence", isOn: $model.livePattern.tracks[tIdx].isLocked)
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .font(.caption)
                }

                Grid(horizontalSpacing: Space.xs, verticalSpacing: Space.xs) {
                    ForEach(model.livePattern.tracks) { trackSeq in
                        let role = RytmTrackRole(rawValue: trackSeq.trackNumber) ?? .bd
                        let start = model.activeSequencerBar * 16
                        GridRow {
                            Button {
                                model.selectedTrackNumber = trackSeq.trackNumber
                            } label: {
                                Text(role.code)
                                    .font(.caption2.weight(.bold).monospaced())
                                    .foregroundStyle(model.selectedTrackNumber == trackSeq.trackNumber ? Palette.accentText : .secondary)
                                    .frame(width: 32, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            ForEach(0..<16, id: \.self) { offset in
                                let stepIdx = start + offset
                                let on = trackSeq.steps[stepIdx].isEnabled
                                Button {
                                    model.selectedTrackNumber = trackSeq.trackNumber
                                    model.toggleStep(stepIdx, trackNumber: trackSeq.trackNumber)
                                } label: {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(on ? Palette.accent : StudioSurface.stepIdle)
                                        .frame(maxWidth: .infinity, minHeight: 16, maxHeight: 16)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(Space.lg)
            .background(StudioSurface.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.md))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(StudioSurface.hairline, lineWidth: 1))
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridProbe("pattern-matrix", area: "pattern-deck")

            // Selected Step Trig Inspector Strip
            HStack(spacing: Space.lg) {
                Text("STEP \(sIdx + 1) P-LOCK & TRIG")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Palette.accentText)

                Toggle("Enabled", isOn: $model.livePattern.tracks[tIdx].steps[sIdx].isEnabled)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)

                Stepper("Vel \(model.livePattern.tracks[tIdx].steps[sIdx].velocity)", value: $model.livePattern.tracks[tIdx].steps[sIdx].velocity, in: 1...127)
                    .controlSize(.small)
                    .font(.caption.monospacedDigit())

                Stepper("Note \(model.livePattern.tracks[tIdx].steps[sIdx].noteOffset)", value: $model.livePattern.tracks[tIdx].steps[sIdx].noteOffset, in: -24...24)
                    .controlSize(.small)
                    .font(.caption.monospacedDigit())

                Stepper("Micro \(model.livePattern.tracks[tIdx].steps[sIdx].microtiming)", value: $model.livePattern.tracks[tIdx].steps[sIdx].microtiming, in: -23...23)
                    .controlSize(.small)
                    .font(.caption.monospacedDigit())

                Toggle("Retrig", isOn: $model.livePattern.tracks[tIdx].steps[sIdx].retrigEnabled)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)

                Spacer()
            }
            .padding(Space.lg)
            .background(StudioSurface.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.md))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(StudioSurface.hairline, lineWidth: 1))
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridProbe("pattern-step-detail", area: "pattern-deck")
        }
        .gridArea("pattern-deck", inset: 0)
    }
}

// MARK: - 3. Scenes & Performance Macro Fader Deck (⌘3)

struct ScenesWorkspaceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let pIdx = RytmParameter.clamp(model.selectedPerfPadIndex, min: 0, max: 11)

        VStack(alignment: .leading, spacing: Space.lg) {
            HStack(spacing: Space.md) {
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("SCENES & PERFORMANCE MACROS")
                        .font(.headline)
                    Text("Tip: Switch the left 4×3 Pads to SCENE or PERF mode (or Option-click pads to Lock).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Roll Scenes", systemImage: "sparkles") {
                    model.randomizeScenes()
                }
                .controlSize(.small)
                Button("Roll Perf", systemImage: "wand.and.stars") {
                    model.randomizePerformances()
                }
                .controlSize(.small)
                Button("Commit to Kit", systemImage: "arrow.down.doc.fill") {
                    model.commitPerformancesToKit()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(Space.lg)
            .background(StudioSurface.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.md))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(StudioSurface.hairline, lineWidth: 1))
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridProbe("scenes-toolbar", area: "scenes-deck")

            VStack(alignment: .leading, spacing: Space.md) {
                HStack {
                    Text("12 PERFORMANCE MACRO FADERS (P1–P12)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Toggle("Lock Selected Pad P\(pIdx + 1)", isOn: $model.liveKit.performances[pIdx].isLocked)
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .font(.caption)
                }

                HStack(spacing: Space.sm) {
                    ForEach(model.liveKit.performances) { perf in
                        VerticalFaderView(
                            label: "P\(perf.padIndex + 1)",
                            value: perf.depth,
                            maxValue: 127,
                            accent: perf.isLocked ? StudioSurface.lockGold : Palette.accent,
                            onChange: { newDepth in
                                model.selectedPerfPadIndex = perf.padIndex
                                model.liveKit.performances[perf.padIndex].depth = newDepth
                            }
                        )
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(Space.lg)
            .background(StudioSurface.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.md))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(StudioSurface.hairline, lineWidth: 1))
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridProbe("scenes-faders", area: "scenes-deck")

            // Selected Performance Pad 4-Slot Assignment Summary
            HStack(spacing: Space.lg) {
                Text("P\(pIdx + 1) TARGETS:")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Palette.accentText)
                ForEach(Array(model.liveKit.performances[pIdx].entries.prefix(4).enumerated()), id: \.offset) { idx, entry in
                    Text(entry.isAssigned ? "T\(entry.trackIndex + 1) \(entry.destination.label) (\(entry.value >= 0 ? "+\(entry.value)" : "\(entry.value)"))" : "Slot \(idx + 1): —")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(entry.isAssigned ? .primary : .secondary)
                }
                Spacer()
            }
            .padding(Space.lg)
            .background(StudioSurface.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.md))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(StudioSurface.hairline, lineWidth: 1))
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridProbe("scenes-targets", area: "scenes-deck")
        }
        .gridArea("scenes-deck", inset: 0)
    }
}

// MARK: - 4. 12-Channel Console & Dual 2D XY Vector Deck (⌘4)

struct MixerWorkspaceView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        VStack(alignment: .leading, spacing: Space.lg) {
            VStack(alignment: .leading, spacing: Space.md) {
                HStack {
                    Text("12-CHANNEL ANALOG MIXER")
                        .font(.caption.weight(.bold))
                    Spacer()
                    Toggle("Limit Filter Resonance Safety Cap", isOn: $model.limitFilterResonance)
                        .toggleStyle(.checkbox)
                        .controlSize(.small)
                        .font(.caption)
                }

                HStack(spacing: Space.xs) {
                    ForEach(model.liveKit.tracks) { track in
                        let idx = track.trackNumber - 1
                        VStack(spacing: Space.xs) {
                            VerticalFaderView(
                                label: track.role.code,
                                value: track.level,
                                maxValue: 127,
                                accent: track.isMuted ? StudioSurface.muteRed : Palette.accent,
                                onChange: { newLvl in
                                    model.liveKit.tracks[idx].level = newLvl
                                    model.persistActiveKitIfBound()
                                }
                            )
                            Button(track.isMuted ? "MUT" : "ON") {
                                model.liveKit.tracks[idx].isMuted.toggle()
                            }
                            .font(.system(size: 9, weight: .bold))
                            .buttonStyle(.bordered)
                            .tint(track.isMuted ? StudioSurface.muteRed : StudioSurface.soloGreen)
                            .controlSize(.mini)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(Space.lg)
            .background(StudioSurface.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.md))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(StudioSurface.hairline, lineWidth: 1))
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridProbe("mixer-faders", area: "mixer-deck")

            HStack(alignment: .top, spacing: Space.lg) {
                XYVectorPadView(
                    title: "XY 1 · Filter Cutoff & Resonance",
                    xLabel: "FRQ",
                    yLabel: "RES",
                    xNormalized: $model.xy1X,
                    yNormalized: $model.xy1Y,
                    springBack: $model.xy1Spring,
                    onDragChanged: { x, y in model.applyXY1(x: x, y: y) }
                )

                XYVectorPadView(
                    title: "XY 2 · Delay Feedback & Distortion",
                    xLabel: "FDB",
                    yLabel: "AMT",
                    xNormalized: $model.xy2X,
                    yNormalized: $model.xy2Y,
                    springBack: $model.xy2Spring,
                    onDragChanged: { x, y in model.applyXY2(x: x, y: y) }
                )

                ParameterPageCard(
                    page: model.liveKit.mfx.compressorPage,
                    parentLocked: model.liveKit.isLocked || model.liveKit.mfx.isLocked,
                    selectedParamID: nil,
                    onSelectParam: { _, idx in model.selectedParam = SelectedParamFocus(trackNumber: 13, pageKind: .compressor, paramIndex: idx) },
                    onChangeParam: { idx, val in model.updateParameter(trackNumber: 13, pageKind: .compressor, paramIndex: idx, newValue: val) },
                    onToggleParamLock: { idx in model.toggleParameterLock(trackNumber: 13, pageKind: .compressor, paramIndex: idx) },
                    onTogglePageLock: { model.togglePageLock(trackNumber: 13, pageKind: .compressor) },
                    headerTrailing: { EmptyView() }
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridProbe("mixer-xy-fx", area: "mixer-deck")
        }
        .gridArea("mixer-deck", inset: 0)
    }
}

// MARK: - 5. 12-Slot Snapshot Morph & Library Deck (⌘5)

struct SnapshotsWorkspaceView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \KitDocument.updatedAt, order: .reverse) private var kitDocs: [KitDocument]
    @Query(sort: \SnapshotBankDocument.createdAt, order: .reverse) private var bankDocs: [SnapshotBankDocument]

    private let slotColumns = Array(repeating: GridItem(.flexible(minimum: 112), spacing: Space.sm), count: 4)

    var body: some View {
        @Bindable var model = model

        VStack(alignment: .leading, spacing: Space.lg) {
            VStack(alignment: .leading, spacing: Space.md) {
                HStack {
                    Text("12-SLOT KIT SNAPSHOTS · \(model.liveBank.name.uppercased())")
                        .font(.headline)
                    Spacer()
                    if !bankDocs.isEmpty {
                        Menu("Bank (\(bankDocs.count))") {
                            ForEach(bankDocs) { bDoc in
                                Button(bDoc.title) { model.liveBank = bDoc.decodedBank }
                            }
                        }
                        .controlSize(.small)
                        .fixedSize()
                    }
                }

                HStack(spacing: Space.md) {
                    Picker("Slot A", selection: $model.liveBank.slotA) {
                        ForEach(0..<12, id: \.self) { idx in Text("A: S\(idx + 1)").tag(idx) }
                    }
                    .frame(width: 112)

                    Slider(
                        value: Binding(get: { model.morphPosition }, set: { model.scrubMorph(to: $0) }),
                        in: 0...1
                    )

                    Text("\(Int((model.morphPosition * 100).rounded()))%")
                        .font(.callout.monospacedDigit().weight(.bold))
                        .frame(width: 48, alignment: .trailing)

                    Picker("Slot B", selection: $model.liveBank.slotB) {
                        ForEach(0..<12, id: \.self) { idx in Text("B: S\(idx + 1)").tag(idx) }
                    }
                    .frame(width: 112)
                }

                LazyVGrid(columns: slotColumns, spacing: Space.sm) {
                    ForEach(0..<12, id: \.self) { idx in
                        let stored = model.liveBank.slots[idx]
                        let isA = model.liveBank.slotA == idx
                        let isB = model.liveBank.slotB == idx

                        Button {
                            if NSEvent.modifierFlags.contains(.option) || stored == nil {
                                model.captureSnapshot(slot: idx)
                            } else {
                                model.recallSnapshot(slot: idx)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: Space.xs) {
                                HStack {
                                    Text("S\(idx + 1)")
                                        .font(.caption.weight(.bold))
                                    Spacer()
                                    if isA { Text("A").font(.caption2.weight(.heavy)).foregroundStyle(Palette.accentText) }
                                    if isB { Text("B").font(.caption2.weight(.heavy)).foregroundStyle(StudioSurface.pLockCyan) }
                                }
                                Text(stored?.name ?? "Empty — Click to Save")
                                    .font(.caption2)
                                    .foregroundStyle(stored == nil ? .secondary : .primary)
                                    .lineLimit(1)
                            }
                            .padding(Space.sm)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(RoundedRectangle(cornerRadius: Radius.sm).fill(stored != nil ? StudioSurface.padIdle : StudioSurface.encoderWell))
                            .overlay(RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(isA || isB ? Palette.accent : StudioSurface.hairline, lineWidth: isA || isB ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(Space.lg)
            .background(StudioSurface.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.md))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(StudioSurface.hairline, lineWidth: 1))
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridProbe("snap-morph", area: "snap-deck")

            VStack(alignment: .leading, spacing: Space.sm) {
                Text("IMPORTED & SAVED KITS (\(kitDocs.count))")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.flexible(minimum: 180), spacing: Space.sm), GridItem(.flexible(minimum: 180), spacing: Space.sm), GridItem(.flexible(minimum: 180), spacing: Space.sm)], spacing: Space.sm) {
                    ForEach(kitDocs.prefix(9)) { doc in
                        let isCurrent = model.selectedKitDocID == doc.id
                        Button {
                            model.loadKitDocument(doc)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(doc.title)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                                Text(doc.summary)
                                    .font(.system(size: 10).monospaced())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(Space.sm)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: Radius.sm).fill(isCurrent ? Palette.accent.opacity(0.18) : StudioSurface.padIdle))
                            .overlay(RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(isCurrent ? Palette.accent : StudioSurface.hairline, lineWidth: isCurrent ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(Space.lg)
            .background(StudioSurface.card)
            .clipShape(RoundedRectangle(cornerRadius: Radius.md))
            .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(StudioSurface.hairline, lineWidth: 1))
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridProbe("snap-kits", area: "snap-deck")
        }
        .gridArea("snap-deck", inset: 0)
    }
}
