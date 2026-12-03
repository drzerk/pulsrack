import AppKit
import SwiftUI
import ColliderKit

// MARK: - 1. Collider Radial-Glow Velocity / Chromatic Pad

struct ColliderGlowPad: View {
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
                RoundedRectangle(cornerRadius: Radius.xs)
                    .fill(
                        RadialGradient(
                            colors: [
                                isMuted || isDimmed ? StudioSurface.tileDark : glowColor.opacity(isSelected ? 0.82 : 0.42),
                                isMuted || isDimmed ? StudioSurface.card : glowColor.opacity(isSelected ? 0.28 : 0.10),
                            ],
                            center: .center,
                            startRadius: 2,
                            endRadius: 68
                        )
                    )

                RoundedRectangle(cornerRadius: Radius.xs)
                    .strokeBorder(
                        isSelected ? Color.primary : glowColor.opacity(0.45),
                        style: StrokeStyle(lineWidth: isSelected ? 2 : 1, dash: isSelected ? [6, 4] : [])
                    )

                VStack(spacing: 2) {
                    if !topBadge.isEmpty || isLocked || isMuted {
                        HStack(spacing: Space.xs) {
                            Text(topBadge)
                                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                            Spacer(minLength: 0)
                            if isLocked {
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(StudioSurface.lockGold)
                            }
                            if isMuted {
                                Text("M")
                                    .font(.system(size: 9, weight: .heavy))
                                    .foregroundStyle(StudioSurface.colliderCrimson)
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
                            .font(.system(size: 9, weight: .medium).monospaced())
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

// MARK: - 2. Collider Metallic Beveled Scope / Action Button

struct ColliderActionTile: View {
    let label: String
    var tint: Color = StudioSurface.tileDark
    var isActive: Bool = false
    var filled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Spacer(minLength: 0)
                Text(label)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(filled ? Color.white : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                if isActive {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(StudioSurface.colliderCrimson)
                        .frame(height: 2)
                        .padding(.horizontal, Space.xs)
                }
            }
            .padding(.horizontal, Space.xs)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 2)
                    .fill(
                        LinearGradient(
                            colors: filled
                                ? [tint.opacity(0.92), tint.opacity(0.62)]
                                : [tint.opacity(0.55), StudioSurface.card],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 2)
                    .strokeBorder(isActive ? StudioSurface.colliderCrimson : StudioSurface.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 3. Precision Hairline-Arc Collider Rotary Encoder

extension EnvironmentValues {
    @Entry var fineDials: Bool = false
    @Entry var lockDialsOnClick: Bool = false
}

struct RotaryEncoderView: View {
    @Environment(\.fineDials) private var fineDials
    @Environment(\.lockDialsOnClick) private var lockDialsOnClick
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
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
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
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
                    )

                    // Bright indicator dot on circumference (classic Collider dial look!)
                    let rad = valAngle * .pi / 180.0
                    let dotCenter = CGPoint(x: center.x + cos(rad) * radius, y: center.y + sin(rad) * radius)
                    let dotRect = CGRect(x: dotCenter.x - 2, y: dotCenter.y - 2, width: 4, height: 4)
                    context.fill(Path(ellipseIn: dotRect), with: .color(.primary))
                }
                .frame(width: StudioLayout.encoderDialSize, height: StudioLayout.encoderDialSize)

                VStack(spacing: 0) {
                    Text(parameter.formattedValue)
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(isEffectivelyLocked ? StudioSurface.lockGold : .primary)
                        .lineLimit(1)
                    if parameter.isLocked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 7))
                            .foregroundStyle(StudioSurface.lockGold)
                    }
                }
            }

            Text(parameter.shortName)
                .font(.system(size: 9, weight: .bold))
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
        .help("\(parameter.name) (\(parameter.minValue)…\(parameter.maxValue)) — Drag, Shift-drag fine, Double-click reset, Option-click Lock")
    }
}

// MARK: - 4. Collider Watermark 8-Dial Parameter Block (Screen 1 Bottom Matrix)

struct ColliderWatermarkDialBlock: View {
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
        ZStack {
            // Iconic giant translucent Collider watermark behind the 4×2 dials
            Text(watermark)
                .font(.system(size: 52, weight: .ultraLight))
                .tracking(2)
                .foregroundStyle(StudioSurface.watermarkInk.opacity(0.38))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .allowsHitTesting(false)

            VStack(spacing: 2) {
                if let btnTitle = headerButtonTitle, let tap = onHeaderTap {
                    HStack {
                        Spacer()
                        Button(btnTitle, action: tap)
                            .font(.system(size: 9, weight: .bold))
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

// MARK: - 5. Collider Crimson-to-Cyan Gradient Mixer Column (Screen 2 Top Half)

struct ColliderGradientMixerStrip: View {
    let indexLabel: String
    let roleCode: String
    let level: Int
    let pan: Int
    let delaySend: Int
    let reverbSend: Int
    let isMuted: Bool
    let isSoloed: Bool
    let onToggleSolo: () -> Void
    let onLevelChange: (Int) -> Void
    let onToggleMute: () -> Void

    var body: some View {
        VStack(spacing: Space.xs) {
            GeometryReader { geo in
                let h = geo.size.height
                let norm = CGFloat(RytmParameter.clamp(level, min: 0, max: 127)) / 127.0
                let fillH = max(4, h * norm)

                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(StudioSurface.encoderWell)

                    RoundedRectangle(cornerRadius: 2)
                        .fill(
                            LinearGradient(
                                colors: isMuted
                                    ? [StudioSurface.colliderSlate.opacity(0.35), StudioSurface.colliderSlate.opacity(0.55)]
                                    : [StudioSurface.colliderCrimson, StudioSurface.colliderCyan],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        )
                        .frame(height: fillH)

                    Text("\(level)")
                        .font(.caption.monospacedDigit().weight(.bold))
                        .foregroundStyle(.white)
                        .shadow(radius: 2)
                        .padding(.bottom, Space.sm)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { drag in
                        let ratio = 1.0 - min(max(drag.location.y / max(1, h), 0), 1)
                        onLevelChange(Int((ratio * 127.0).rounded()))
                    }
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 2) {
                Text(pan == 64 ? "C" : (pan < 64 ? "L\(64 - pan)" : "R\(pan - 64)"))
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.primary)
                Text("Pan")
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary)

                Text("\(delaySend)")
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(StudioSurface.colliderCyan)
                Text("Del")
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary)

                Text("\(reverbSend)")
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(StudioSurface.colliderBlue)
                Text("Rev")
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary)
            }

            Button(action: onToggleSolo) {
                Text("S\(indexLabel)")
                    .font(.caption2.weight(.heavy).monospacedDigit())
                    .foregroundStyle(isSoloed ? StudioSurface.colliderSandGold : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.xs)
                    .background(StudioSurface.tileDark, in: RoundedRectangle(cornerRadius: 2))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Solo track \(indexLabel)")

            Button(action: onToggleMute) {
                Text("M\(indexLabel)")
                    .font(.caption2.weight(.heavy).monospacedDigit())
                    .foregroundStyle(isMuted ? StudioSurface.colliderCrimson : StudioSurface.muteGreen)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.xs)
                    .background(StudioSurface.tileDark, in: RoundedRectangle(cornerRadius: 2))
            }
            .buttonStyle(.plain)
        }
        .padding(Space.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.card)
        .overlay(
            Rectangle()
                .strokeBorder(StudioSurface.hairline.opacity(0.6), lineWidth: 1)
        )
    }
}

// MARK: - 6. Collider Watermark Square 2D XY Pad (Screen 2 Bottom Half: Filter · Drive · FX)

struct ColliderWatermarkXYPad: View {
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

                Text(watermarkTitle)
                    .font(.system(size: 44, weight: .thin))
                    .foregroundStyle(puckColor.opacity(0.42))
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
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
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
