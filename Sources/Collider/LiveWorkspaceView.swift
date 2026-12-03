import SwiftUI
import ColliderKit

// MARK: - SCREEN 6: Pattern and Kit banks with the live console

struct LiveWorkspaceView: View {
    @Environment(AppModel.self) private var model
    private static let bankLetters = ["A", "B", "C", "D", "E", "F", "G", "H"]

    var body: some View {
        VStack(spacing: Space.xs) {
            bank(
                title: "PATTERNS · \(model.projectA.name.uppercased())",
                tint: StudioSurface.colliderMagenta,
                bank: model.activeBankA,
                selectBank: { model.activeBankA = $0 },
                isFilled: { !model.projectA.slots[$0].isEmpty },
                isActive: { model.selectedSlotA == $0 }
            ) { slot in
                model.selectedSlotA = slot
                if model.projectA.slots[slot].isEmpty {
                    model.storeLiveIntoProjectSlot(isProjectA: true, slotIndex: slot)
                } else {
                    model.loadSlotFromProject(isProjectA: true, slotIndex: slot)
                }
            }
            .gridProbe("live-patterns-bank", area: "live-page")

            bank(
                title: "KITS · \(model.liveKit.name.uppercased())",
                tint: StudioSurface.colliderUmber,
                bank: model.activeKitBank,
                selectBank: { model.activeKitBank = $0 },
                isFilled: { model.projectA.rytmKit(for: model.projectA.slots[$0]) != nil },
                isActive: { model.projectA.slots[$0].rytmKitID == model.liveKit.id }
            ) { model.loadKit(fromSlot: $0) }
            .gridProbe("live-dual-kits", area: "live-page")

            HStack(spacing: Space.xs) {
                console
                side
            }
            .frame(height: 208)
            .gridProbe("live-bottom-console", area: "live-page")
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gridArea("live-page", inset: Space.sm)
    }

    private func bank(title: String, tint: Color, bank: Int, selectBank: @escaping (Int) -> Void,
                      isFilled: @escaping (Int) -> Bool, isActive: @escaping (Int) -> Bool,
                      select: @escaping (Int) -> Void) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2.weight(.heavy)).foregroundStyle(.primary).lineLimit(1)
            HStack(spacing: 2) {
                ForEach(0..<8, id: \.self) { b in
                    ColliderActionTile(label: Self.bankLetters[b], tint: tint, isActive: bank == b, filled: bank == b) { selectBank(b) }
                }
            }
            .frame(height: 28)
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 2) {
                    ForEach(0..<8, id: \.self) { col in
                        let number = row * 8 + col
                        let slot = bank * 16 + number
                        ColliderActionTile(
                            label: "\(number + 1)",
                            tint: isFilled(slot) ? tint : StudioSurface.tileDark,
                            isActive: isActive(slot),
                            filled: isActive(slot)
                        ) { select(slot) }
                    }
                }
            }
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(tint.opacity(0.10))
        .overlay(Rectangle().strokeBorder(StudioSurface.hairline, lineWidth: 1))
    }

    /// Solo, Mute, pad and Performance depth for each Track, over the Commit ribbon.
    private var console: some View {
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
                            isSelected: model.selectedTrackNumber == t.trackNumber,
                            isMuted: t.isMuted
                        ) {
                            if model.liveMuteMode {
                                model.liveKit.tracks[idx].isMuted.toggle()
                            } else {
                                model.triggerTrackPad(t.trackNumber)
                            }
                        }
                        depthTile(idx)
                    }
                }
            }
            HStack(spacing: Space.xs) {
                ColliderActionTile(label: "COMMIT", tint: StudioSurface.colliderCrimson, filled: true) {
                    model.commitPerformancesToKit()
                }
                .frame(width: 84)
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
                .frame(maxHeight: .infinity)
                .background(StudioSurface.colliderMagenta.opacity(0.28))
                Text("MACRO \(Int((model.songMacroValue * 100).rounded()))%")
                    .font(.caption2.monospacedDigit().weight(.heavy))
                    .frame(width: 84)
            }
            .frame(height: 32)
        }
    }

    /// Drag up or down to set the depth of one Performance.
    private func depthTile(_ idx: Int) -> some View {
        let depth = model.liveKit.performances[idx].depth
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                StudioSurface.colliderMagenta.opacity(0.18)
                StudioSurface.colliderMagenta.opacity(0.55).frame(width: geo.size.width * CGFloat(depth) / 127)
                Text("\(depth)").font(.caption2.monospacedDigit().weight(.bold)).frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let ratio = min(max(drag.location.x / max(1, geo.size.width), 0), 1)
                model.liveKit.performances[idx].depth = Int((ratio * 127).rounded())
            })
        }
        .frame(height: 32)
        .accessibilityElement()
        .accessibilityLabel("Performance \(idx + 1) depth")
        .accessibilityValue("\(depth)")
        .accessibilityAdjustableAction { direction in
            model.liveKit.performances[idx].depth = min(max(depth + (direction == .increment ? 8 : -8), 0), 127)
        }
    }

    private var side: some View {
        VStack(spacing: 2) {
            pair(("Vol ↑", { model.nudgeLive(nil, by: 6, "Volume Up") }), ("Vol ↓", { model.nudgeLive(nil, by: -6, "Volume Down") }))
            pair(("Amp ↑", { model.nudgeLive("DEC", by: 12, "Longer Amp Decay") }), ("Amp ↓", { model.nudgeLive("DEC", by: -12, "Shorter Amp Decay") }))
            pair(("FX ↑", { model.raiseSends(by: 12, "FX Sends Up") }), ("FX ↓", { model.raiseSends(by: -12, "FX Sends Down") }))
            HStack(spacing: 2) {
                ColliderActionTile(label: "MUTES", tint: StudioSurface.colliderEmerald, isActive: model.liveMuteMode, filled: model.liveMuteMode) {
                    model.liveMuteMode.toggle()
                }
                .help("Pads mute instead of playing")
                ColliderActionTile(label: "CM") {
                    for i in model.liveKit.tracks.indices {
                        model.liveKit.tracks[i].isMuted = false
                        model.liveKit.tracks[i].isSoloed = false
                    }
                }
                .help("Clear all Mutes and Solos")
            }
            ColliderActionTile(label: "SONG") { model.playRandomSlot() }
                .help("Jump to another filled slot of Project A")
            HStack(spacing: 2) {
                ColliderActionTile(label: "REV SMP") { model.runKitTool(.reverse, "Reverse Samples") }
                ColliderActionTile(label: "HIGH FX", tint: StudioSurface.colliderCyan) { model.raiseSends(by: 48, "High FX") }
            }
            Menu("Analog Four") {
                ForEach(A4Flavor.allCases) { flavor in Button(flavor.rawValue) { model.rollA4Flavor(flavor) } }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .font(.caption2.weight(.bold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(StudioSurface.colliderBlue.opacity(0.28))
            pair(("UNDO", { model.undo() }), ("REDO", { model.redo() }))
        }
        .frame(width: 144)
    }

    private func pair(_ left: (String, () -> Void), _ right: (String, () -> Void)) -> some View {
        HStack(spacing: 2) {
            ColliderActionTile(label: left.0, action: left.1)
            ColliderActionTile(label: right.0, action: right.1)
        }
    }
}
