import AppKit
import SwiftUI
import ColliderKit

/// Precision GPU-drawn rotary encoder with bipolar/unipolar arc, Shift fine-drag, double-click reset, and Lock toggle.
struct RotaryEncoderView: View {
    let parameter: RytmParameter
    let accent: Color
    let isSelected: Bool
    let isEffectivelyLocked: Bool
    let onSelect: () -> Void
    let onChange: (Int) -> Void
    let onToggleLock: () -> Void

    @Environment(\.appearsActive) private var appearsActive
    @State private var dragStartValue: Int?

    var body: some View {
        let activeAccent = appearsActive ? accent : Color.secondary

        VStack(spacing: Space.xs) {
            ZStack(alignment: .topTrailing) {
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) / 2 - 4
                    let startDeg = 135.0
                    let sweepDeg = 270.0

                    // Outer well
                    let wellRect = CGRect(
                        x: center.x - radius,
                        y: center.y - radius,
                        width: radius * 2,
                        height: radius * 2
                    )
                    context.fill(Path(ellipseIn: wellRect), with: .color(StudioSurface.encoderWell))

                    // Background arc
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

                    // Value arc (bipolar from 12 o'clock, unipolar from 7:30)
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
                        with: .color(isEffectivelyLocked ? StudioSurface.lockGold : activeAccent),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )

                    // Pointer needle
                    let rad = valAngle * .pi / 180.0
                    let innerR = radius * 0.28
                    let outerR = radius * 0.78
                    var needle = Path()
                    needle.move(to: CGPoint(x: center.x + cos(rad) * innerR, y: center.y + sin(rad) * innerR))
                    needle.addLine(to: CGPoint(x: center.x + cos(rad) * outerR, y: center.y + sin(rad) * outerR))
                    context.stroke(
                        needle,
                        with: .color(.primary),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
                    )
                }
                .frame(width: StudioLayout.encoderDialSize, height: StudioLayout.encoderDialSize)

                if parameter.isLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(StudioSurface.lockGold)
                        .padding(2)
                }
            }

            Text(parameter.shortName)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(parameter.formattedValue)
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(isSelected ? Palette.accentText : .primary)
                .contentTransition(.numericText())
                .lineLimit(1)
        }
        .frame(width: StudioLayout.encoderCellWidth)
        .padding(.vertical, Space.xs)
        .background(
            RoundedRectangle(cornerRadius: Radius.sm)
                .fill(isSelected ? Palette.accent.opacity(0.12) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.sm)
                .strokeBorder(isSelected ? Palette.accent.opacity(0.55) : Color.clear, lineWidth: 1)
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
                    let fine = NSEvent.modifierFlags.contains(.shift)
                    let span = max(1, parameter.maxValue - parameter.minValue)
                    let pixelsPerFullSweep: CGFloat = fine ? 420 : 140
                    let delta = Int(((-drag.translation.height) / pixelsPerFullSweep * CGFloat(span)).rounded())
                    onChange(RytmParameter.clamp(base + delta, min: parameter.minValue, max: parameter.maxValue))
                }
                .onEnded { _ in
                    dragStartValue = nil
                }
        )
        .simultaneousGesture(
            TapGesture(count: 2).onEnded {
                onSelect()
                onChange(parameter.defaultValue)
            }
        )
        .simultaneousGesture(
            TapGesture(count: 1).onEnded {
                if NSEvent.modifierFlags.contains(.option) {
                    onToggleLock()
                } else {
                    onSelect()
                }
            }
        )
        .contextMenu {
            Button(parameter.isLocked ? "Unlock Parameter" : "Lock Parameter") {
                onToggleLock()
            }
            Button("Reset to Default (\(parameter.defaultValue))") {
                onChange(parameter.defaultValue)
            }
        }
        .help("\(parameter.name) (\(parameter.minValue)…\(parameter.maxValue)) — Drag to adjust, Shift-drag for fine, Double-click to reset, Option-click to Lock")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parameter.name)
        .accessibilityValue("\(parameter.formattedValue)\(isEffectivelyLocked ? ", locked" : "")")
        .accessibilityAdjustableAction { direction in
            let step = max(1, (parameter.maxValue - parameter.minValue) / 32)
            switch direction {
            case .increment: onChange(RytmParameter.clamp(parameter.value + step, min: parameter.minValue, max: parameter.maxValue))
            case .decrement: onChange(RytmParameter.clamp(parameter.value - step, min: parameter.minValue, max: parameter.maxValue))
            @unknown default: break
            }
        }
    }
}

/// Reusable Elektron-style parameter block card (`Synth`, `Sample`, `Filter`, `Amp`, `LFO`, `Trig`, or `MFX` page).
struct ParameterPageCard<HeaderTrailing: View>: View {
    let page: RytmPage
    let parentLocked: Bool
    let selectedParamID: String?
    let onSelectParam: (RytmParameter, Int) -> Void
    let onChangeParam: (Int, Int) -> Void
    let onToggleParamLock: (Int) -> Void
    let onTogglePageLock: () -> Void
    @ViewBuilder var headerTrailing: () -> HeaderTrailing

    private let columns = Array(repeating: GridItem(.flexible(minimum: 64), spacing: Space.xs), count: 4)

    var body: some View {
        let pageAccent = StudioSurface.pageAccent(page.kind)
        let locked = parentLocked || page.isLocked

        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: Space.sm) {
                Circle()
                    .fill(pageAccent)
                    .frame(width: Space.sm, height: Space.sm)

                Text(page.kind.title.uppercased())
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.primary)

                Spacer(minLength: Space.xs)

                headerTrailing()

                Button {
                    onTogglePageLock()
                } label: {
                    Image(systemName: locked ? "lock.fill" : "lock.open")
                        .font(.caption)
                        .foregroundStyle(locked ? StudioSurface.lockGold : .secondary)
                }
                .buttonStyle(.plain)
                .help(page.isLocked ? "Unlock \(page.kind.title) Page" : "Lock \(page.kind.title) Page against Flavors & Morph")
            }
            .padding(.horizontal, Space.md)
            .padding(.vertical, Space.sm)
            .background(StudioSurface.cardHeader)

            if page.parameters.isEmpty {
                Text("Machine Disabled")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                LazyVGrid(columns: columns, spacing: Space.sm) {
                    ForEach(Array(page.parameters.enumerated()), id: \.element.id) { idx, param in
                        RotaryEncoderView(
                            parameter: param,
                            accent: pageAccent,
                            isSelected: selectedParamID == param.id,
                            isEffectivelyLocked: locked || param.isLocked,
                            onSelect: { onSelectParam(param, idx) },
                            onChange: { newVal in onChangeParam(idx, newVal) },
                            onToggleLock: { onToggleParamLock(idx) }
                        )
                    }
                }
                .padding(.horizontal, Space.sm)
                .padding(.bottom, Space.sm)
            }
        }
        .background(StudioSurface.card)
        .clipShape(RoundedRectangle(cornerRadius: Radius.md))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.md)
                .strokeBorder(StudioSurface.hairline, lineWidth: 1)
        )
    }
}

/// Interactive 2D XY Performance Pad with crosshair grid and optional spring-back on release.
struct XYVectorPadView: View {
    let title: String
    let xLabel: String
    let yLabel: String
    @Binding var xNormalized: Double
    @Binding var yNormalized: Double
    @Binding var springBack: Bool
    let onDragChanged: (Double, Double) -> Void

    @State private var anchor: (Double, Double)?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack {
                Text(title)
                    .font(.caption.weight(.bold))
                Spacer()
                Toggle("Spring", isOn: $springBack)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.caption2)
            }

            Canvas { context, size in
                let rect = CGRect(origin: .zero, size: size)
                context.fill(Path(roundedRect: rect, cornerRadius: Radius.sm), with: .color(StudioSurface.encoderWell))

                // Subtle 4x4 grid
                var grid = Path()
                for i in 1...3 {
                    let gx = size.width * CGFloat(i) / 4.0
                    let gy = size.height * CGFloat(i) / 4.0
                    grid.move(to: CGPoint(x: gx, y: 0))
                    grid.addLine(to: CGPoint(x: gx, y: size.height))
                    grid.move(to: CGPoint(x: 0, y: gy))
                    grid.addLine(to: CGPoint(x: size.width, y: gy))
                }
                context.stroke(grid, with: .color(StudioSurface.hairline.opacity(0.6)), lineWidth: 1)

                let px = CGFloat(min(max(xNormalized, 0), 1)) * (size.width - 20) + 10
                let py = (1.0 - CGFloat(min(max(yNormalized, 0), 1))) * (size.height - 20) + 10

                // Active crosshairs
                var cross = Path()
                cross.move(to: CGPoint(x: px, y: 0))
                cross.addLine(to: CGPoint(x: px, y: size.height))
                cross.move(to: CGPoint(x: 0, y: py))
                cross.addLine(to: CGPoint(x: size.width, y: py))
                context.stroke(cross, with: .color(Palette.accent.opacity(0.45)), lineWidth: 1)

                // Glow & puck
                let glowRect = CGRect(x: px - 14, y: py - 14, width: 28, height: 28)
                context.fill(Path(ellipseIn: glowRect), with: .color(Palette.accent.opacity(0.28)))
                let puckRect = CGRect(x: px - 8, y: py - 8, width: 16, height: 16)
                context.fill(Path(ellipseIn: puckRect), with: .color(Palette.accent))
            }
            .frame(width: StudioLayout.xyPadSize, height: StudioLayout.xyPadSize)
            .overlay(
                RoundedRectangle(cornerRadius: Radius.sm)
                    .strokeBorder(StudioSurface.hairline, lineWidth: 1)
            )
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if anchor == nil { anchor = (xNormalized, yNormalized) }
                        let nx = min(max(Double(value.location.x / StudioLayout.xyPadSize), 0), 1)
                        let ny = min(max(1.0 - Double(value.location.y / StudioLayout.xyPadSize), 0), 1)
                        xNormalized = nx
                        yNormalized = ny
                        onDragChanged(nx, ny)
                    }
                    .onEnded { _ in
                        if springBack, let saved = anchor {
                            withAnimation(Motion.quick) {
                                xNormalized = saved.0
                                yNormalized = saved.1
                            }
                            onDragChanged(saved.0, saved.1)
                        }
                        anchor = nil
                    }
            )

            HStack {
                Text("X: \(xLabel) \(Int((xNormalized * 127).rounded()))")
                Spacer()
                Text("Y: \(yLabel) \(Int((yNormalized * 127).rounded()))")
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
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

/// Vertical studio fader used in the 12-channel Mixer and Performance Macro strips.
struct VerticalFaderView: View {
    let label: String
    let value: Int
    let maxValue: Int
    let accent: Color
    let onChange: (Int) -> Void

    var body: some View {
        VStack(spacing: Space.xs) {
            Canvas { context, size in
                let trackRect = CGRect(x: size.width / 2 - 4, y: 8, width: 8, height: size.height - 16)
                context.fill(Path(roundedRect: trackRect, cornerRadius: Radius.xs), with: .color(StudioSurface.encoderWell))

                let norm = CGFloat(value) / CGFloat(max(1, maxValue))
                let fillHeight = (size.height - 16) * norm
                let fillRect = CGRect(
                    x: size.width / 2 - 4,
                    y: size.height - 8 - fillHeight,
                    width: 8,
                    height: fillHeight
                )
                context.fill(Path(roundedRect: fillRect, cornerRadius: Radius.xs), with: .color(accent))

                let capY = size.height - 8 - fillHeight
                let capRect = CGRect(x: size.width / 2 - 12, y: capY - 6, width: 24, height: 12)
                context.fill(Path(roundedRect: capRect, cornerRadius: Radius.xs), with: .color(.primary))
            }
            .frame(width: 32, height: StudioLayout.faderHeight)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                    let usable = StudioLayout.faderHeight - 16
                    let norm = 1.0 - min(max((drag.location.y - 8) / usable, 0), 1)
                    onChange(Int((norm * CGFloat(maxValue)).rounded()))
                }
            )

            Text("\(value)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)

            Text(label)
                .font(.caption2.weight(.bold))
        }
    }
}
