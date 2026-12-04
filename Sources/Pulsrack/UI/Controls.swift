import AppKit
import SwiftUI
import PulsrackKit

// MARK: - 1. Pulsrack Radial-Glow Velocity / Chromatic Pad

struct StudioPad: View {
    let title: String
    var subtitle: String = ""
    var topBadge: String = ""
    let glowColor: Color
    var isSelected: Bool = false
    var isLocked: Bool = false
    var isMuted: Bool = false
    /// A flat, quiet pad: an empty slot or a note outside the scale. No mute badge.
    var isDimmed: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.sm)
                    .fill(isMuted || isDimmed ? StudioSurface.tileDark : glowColor.opacity(isSelected ? 0.36 : 0.14))

                RoundedRectangle(cornerRadius: Radius.sm)
                    .strokeBorder(isSelected ? glowColor : StudioSurface.hairline, lineWidth: isSelected ? 2 : 1)

                VStack {
                    Spacer(minLength: 0)
                    Capsule()
                        .fill(isMuted || isDimmed ? StudioSurface.hairline : glowColor)
                        .frame(height: 4)
                        .padding(.horizontal, Space.sm)
                        .padding(.bottom, Space.xs)
                }

                VStack(spacing: 2) {
                    if !topBadge.isEmpty || isLocked || isMuted {
                        HStack(spacing: Space.xs) {
                            Text(topBadge)
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 0)
                            if isLocked {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(StudioSurface.lockGold)
                            }
                            if isMuted {
                                Text("M")
                                    .font(.system(size: 11, weight: .heavy))
                                    .foregroundStyle(StudioSurface.red)
                            }
                        }
                        .padding(.horizontal, Space.xs)
                    }

                    Spacer(minLength: 0)

                    Text(title)
                        .font(.callout.weight(.heavy))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 11, weight: .medium).monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)
                }
                .padding(Space.xs)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 2. Pulsrack Metallic Beveled Scope / Action Button

struct StudioTile: View {
    let label: String
    var tint: Color = StudioSurface.tileDark
    var isActive: Bool = false
    var filled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.studioSmall.weight(filled || isActive ? .bold : .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, Space.xs)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: Radius.xs)
                        .fill(filled ? tint.opacity(0.38) : StudioSurface.tileDark)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.xs)
                        .strokeBorder(filled || isActive ? tint : StudioSurface.hairline, lineWidth: isActive ? 2 : 1)
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 3. Precision Hairline-Arc Pulsrack Rotary Encoder

extension EnvironmentValues {
    @Entry var fineDials: Bool = false
    @Entry var lockDialsOnClick: Bool = false
    /// Names the synth targets a sound's LFO can point at.
    @Entry var dialMachine: RytmMachine? = nil
}

struct RotaryEncoderView: View {
    @Environment(\.fineDials) private var fineDials
    @Environment(\.lockDialsOnClick) private var lockDialsOnClick
    @Environment(\.dialMachine) private var machine
    let parameter: RytmParameter
    let accent: Color
    let isSelected: Bool
    let isEffectivelyLocked: Bool
    let onSelect: () -> Void
    let onChange: (Int) -> Void
    let onToggleLock: () -> Void

    @State private var dragStartValue: Int?

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) / 2 - 2
                    let startDeg = 135.0
                    let sweepDeg = 270.0

                    var bgArc = Path()
                    bgArc.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(startDeg),
                        endAngle: .degrees(startDeg + sweepDeg),
                        clockwise: false
                    )
                    context.stroke(
                        bgArc,
                        with: .color(StudioSurface.encoderRingTrack),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )

                    let norm = parameter.normalized
                    let valAngle = startDeg + sweepDeg * norm
                    var valArc = Path()
                    if parameter.isBipolar {
                        let zeroNorm = Double(-parameter.minValue) / Double(max(1, parameter.maxValue - parameter.minValue))
                        let zeroAngle = startDeg + sweepDeg * zeroNorm
                        valArc.addArc(
                            center: center,
                            radius: radius,
                            startAngle: .degrees(min(zeroAngle, valAngle)),
                            endAngle: .degrees(max(zeroAngle, valAngle)),
                            clockwise: false
                        )
                    } else {
                        valArc.addArc(
                            center: center,
                            radius: radius,
                            startAngle: .degrees(startDeg),
                            endAngle: .degrees(valAngle),
                            clockwise: false
                        )
                    }
                    context.stroke(
                        valArc,
                        with: .color(isEffectivelyLocked ? StudioSurface.lockGold : accent),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )

                    let rad = valAngle * .pi / 180.0
                    var pointer = Path()
                    pointer.move(to: CGPoint(x: center.x + cos(rad) * (radius - 8), y: center.y + sin(rad) * (radius - 8)))
                    pointer.addLine(to: CGPoint(x: center.x + cos(rad) * radius, y: center.y + sin(rad) * radius))
                    context.stroke(pointer, with: .color(.primary), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                .frame(width: StudioLayout.encoderDialSize, height: StudioLayout.encoderDialSize)

                VStack(spacing: 0) {
                    Text(parameter.displayValue(machine: machine))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(isEffectivelyLocked ? StudioSurface.lockGold : .primary)
                        .lineLimit(1)
                    if parameter.isLocked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(StudioSurface.lockGold)
                    }
                }
            }

            Text(parameter.shortName)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(isSelected ? accent : .secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 2)
        .background(
            RoundedRectangle(cornerRadius: Radius.xs)
                .fill(isSelected ? accent.opacity(0.14) : Color.clear)
        )
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { drag in
                    if dragStartValue == nil {
                        dragStartValue = parameter.value
                        onSelect()
                    }
                    let base = dragStartValue ?? parameter.value
                    let fine = fineDials || NSEvent.modifierFlags.contains(.shift)
                    let span = max(1, parameter.maxValue - parameter.minValue)
                    let sweepPx: CGFloat = fine ? 380 : 128
                    let delta = Int(((-drag.translation.height) / sweepPx * CGFloat(span)).rounded())
                    onChange(RytmParameter.clamp(base + delta, min: parameter.minValue, max: parameter.maxValue))
                }
                .onEnded { _ in dragStartValue = nil }
        )
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                onSelect()
                onChange(parameter.defaultValue)
            }
        )
        .simultaneousGesture(
            TapGesture(count: 1).onEnded {
                if lockDialsOnClick || NSEvent.modifierFlags.contains(.option) { onToggleLock() } else { onSelect() }
            }
        )
        .help("\(parameter.name) (\(parameter.minValue)…\(parameter.maxValue)) — Ziehen, mit Shift fein, Doppelklick setzt zurück, Option-Klick sperrt")
    }
}

// MARK: - 4. Pulsrack Watermark 8-Dial Parameter Block (Screen 1 Bottom Matrix)

struct DialBlock: View {
    let watermark: String
    let parameters: [RytmParameter]
    let accent: Color
    let parentLocked: Bool
    let selectedParamID: String?
    var headerButtonTitle: String? = nil
    var onHeaderTap: (() -> Void)? = nil
    let onSelect: (Int) -> Void
    let onChange: (Int, Int) -> Void
    let onToggleLock: (Int) -> Void

    private let cols = Array(repeating: GridItem(.flexible(minimum: 48), spacing: 2), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.xs) {
                Capsule().fill(accent).frame(width: 4, height: 12)
                Text(watermark.uppercased())
                    .font(.studioSmall.weight(.bold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, Space.sm)
            .padding(.top, Space.xs)

            VStack(spacing: 2) {
                if let btnTitle = headerButtonTitle, let tap = onHeaderTap {
                    HStack {
                        Spacer()
                        Button(btnTitle, action: tap)
                            .font(.system(size: 11, weight: .bold))
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                    }
                    .padding(.horizontal, Space.xs)
                }

                LazyVGrid(columns: cols, spacing: Space.xs) {
                    ForEach(0..<8, id: \.self) { idx in
                        if parameters.indices.contains(idx) {
                            let p = parameters[idx]
                            RotaryEncoderView(
                                parameter: p,
                                accent: accent,
                                isSelected: selectedParamID == p.id,
                                isEffectivelyLocked: parentLocked || p.isLocked,
                                onSelect: { onSelect(idx) },
                                onChange: { val in onChange(idx, val) },
                                onToggleLock: { onToggleLock(idx) }
                            )
                        } else {
                            Color.clear
                                .frame(height: StudioLayout.encoderDialSize + 16)
                        }
                    }
                }
                .padding(.horizontal, Space.xs)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.card)
        .overlay(
            RoundedRectangle(cornerRadius: Radius.xs)
                .strokeBorder(StudioSurface.hairline, lineWidth: 1)
        )
    }
}

// MARK: - 6. Pulsrack Watermark Square 2D XY Pad (Screen 2 Bottom Half: Filter · Drive · FX)

struct XYPad: View {
    let watermarkTitle: String
    let xLegend: String
    let yLegend: String
    let puckColor: Color
    @Binding var xNormalized: Double
    @Binding var yNormalized: Double
    let onChanged: (Double, Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = max(40, geo.size.width)
            let h = max(40, geo.size.height)

            ZStack {
                RoundedRectangle(cornerRadius: Radius.xs)
                    .fill(StudioSurface.encoderWell)

                Text(watermarkTitle.uppercased())
                    .font(.studio.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(Space.sm)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .allowsHitTesting(false)

                Canvas { context, size in
                    let px = CGFloat(min(max(xNormalized, 0), 1)) * (size.width - 24) + 12
                    let py = (1.0 - CGFloat(min(max(yNormalized, 0), 1))) * (size.height - 24) + 12

                    var cross = Path()
                    cross.move(to: CGPoint(x: px, y: 0))
                    cross.addLine(to: CGPoint(x: px, y: size.height))
                    cross.move(to: CGPoint(x: 0, y: py))
                    cross.addLine(to: CGPoint(x: size.width, y: py))
                    context.stroke(cross, with: .color(puckColor.opacity(0.32)), lineWidth: 1)

                    let glow = CGRect(x: px - 12, y: py - 12, width: 24, height: 24)
                    context.fill(Path(ellipseIn: glow), with: .color(puckColor.opacity(0.28)))
                    let puck = CGRect(x: px - 8, y: py - 8, width: 16, height: 16)
                    context.fill(Path(ellipseIn: puck), with: .color(puckColor))
                }

                VStack {
                    Spacer()
                    HStack {
                        Text("X: \(xLegend) \(Int((xNormalized * 127).rounded()))")
                        Spacer()
                        Text("Y: \(yLegend) \(Int((yNormalized * 127).rounded()))")
                    }
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(puckColor.opacity(0.85))
                    .padding(Space.sm)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: Radius.xs)
                    .strokeBorder(StudioSurface.hairline, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    let nx = min(max(Double(drag.location.x / w), 0), 1)
                    let ny = min(max(1.0 - Double(drag.location.y / h), 0), 1)
                    xNormalized = nx
                    yNormalized = ny
                    onChanged(nx, ny)
                }
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
