import AppKit
import SwiftUI
import PulsrackKit

/// One channel of the mixer, built like a desk: scribble strip, sends and pan, fader, mute and solo.
struct MixerStrip: View {
    let indexLabel: String
    let roleCode: String
    let level: Int
    var signal: Signal? = nil
    let pan: RytmParameter?
    let delaySend: RytmParameter?
    let reverbSend: RytmParameter?
    let isMuted: Bool
    let isSoloed: Bool
    let onToggleSolo: () -> Void
    let onLevelChange: (Int) -> Void
    let onKnobChange: (String, Int) -> Void
    let onToggleMute: () -> Void

    var body: some View {
        VStack(spacing: Space.xs) {
            Text(roleCode)
                .font(.studio.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, Space.xs)
                .background(StudioSurface.tileDark, in: RoundedRectangle(cornerRadius: Radius.xs))

            if let delaySend { Knob(label: "DEL", parameter: delaySend, tint: StudioSurface.cyan) { onKnobChange("DEL", $0) } }
            if let reverbSend { Knob(label: "REV", parameter: reverbSend, tint: StudioSurface.blue) { onKnobChange("REV", $0) } }
            if let pan { Knob(label: "PAN", parameter: pan, tint: StudioSurface.amber, centered: true) { onKnobChange("PAN", $0) } }

            HStack(spacing: Space.xs) {
                Fader(level: level, isMuted: isMuted, name: "\(roleCode) level", onChange: onLevelChange)
                    .frame(maxWidth: .infinity)
                VUMeter(signal: signal, name: "\(roleCode) signal")
            }
            .frame(maxWidth: .infinity, minHeight: 96, maxHeight: .infinity)

            Text("\(level)")
                .font(.studio.weight(.semibold).monospacedDigit())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 2)
                .background(StudioSurface.encoderWell, in: RoundedRectangle(cornerRadius: Radius.xs))

            key("S", lit: isSoloed, color: StudioSurface.amber, help: "Solo Spur \(indexLabel)", action: onToggleSolo)
            key("M", lit: isMuted, color: StudioSurface.red, help: "Mute Spur \(indexLabel)", action: onToggleMute)
        }
        .padding(Space.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioSurface.card, in: RoundedRectangle(cornerRadius: Radius.xs))
        .overlay(RoundedRectangle(cornerRadius: Radius.xs).strokeBorder(StudioSurface.hairline, lineWidth: 1))
    }

    /// A square key with a lamp.
    private func key(_ title: String, lit: Bool, color: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Space.xs) {
                Circle().fill(lit ? color : StudioSurface.encoderRingTrack).frame(width: 8, height: 8)
                    .shadow(color: lit ? color : .clear, radius: 4)
                Text("\(title)\(indexLabel)").font(.studioSmall.weight(.bold).monospacedDigit()).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 24)
            .background(lit ? color.opacity(0.24) : StudioSurface.tileDark, in: RoundedRectangle(cornerRadius: Radius.xs))
            .overlay(RoundedRectangle(cornerRadius: Radius.xs).strokeBorder(lit ? color : StudioSurface.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityAddTraits(lit ? .isSelected : [])
    }
}

/// What an audio input hears: the current peak and the highest of the last moments, 0...1.
struct Signal: Equatable {
    var peak: Float
    var hold: Float
}

/// A segmented level meter from -48 to 0 dB full scale. Dark when no input feeds it.
struct VUMeter: View {
    let signal: Signal?
    let name: String

    private static let segments = 24
    private static let floor = 48.0

    private static func share(_ value: Float) -> Double {
        value > 0 ? min(max((20 * log10(Double(value)) + floor) / floor, 0), 1) : 0
    }

    var body: some View {
        Canvas { context, size in
            context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 2), with: .color(.black.opacity(0.55)))
            let step = size.height / CGFloat(Self.segments)
            let lit = Int((Self.share(signal?.peak ?? 0) * Double(Self.segments)).rounded())
            let held = Int((Self.share(signal?.hold ?? 0) * Double(Self.segments)).rounded())
            for index in 0..<Self.segments {
                let db = Double(index + 1) / Double(Self.segments) * Self.floor - Self.floor
                let color = db > -3 ? StudioSurface.red : db > -12 ? StudioSurface.amber : StudioSurface.green
                let on = index < lit || (held > 0 && index == held - 1)
                let block = CGRect(x: 2, y: size.height - CGFloat(index + 1) * step + 1, width: size.width - 4, height: max(1, step - 2))
                context.fill(Path(block), with: .color(color.opacity(on ? 1 : 0.14)))
            }
        }
        .frame(width: 12)
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(signal.map { $0.peak > 0 ? "\(Int(20 * log10(Double($0.peak)))) Dezibel" : "silent" } ?? "kein Eingang")
    }
}

/// A long-throw fader: slot, scale and a ridged cap. Drag moves it, Shift-drag moves it finely,
/// a click on the track jumps there, a double click goes back to 100.
private struct Fader: View {
    let level: Int
    let isMuted: Bool
    let name: String
    let onChange: (Int) -> Void

    @State private var dragStart: Int?
    @Environment(\.colorScheme) private var scheme

    private static let capHeight: CGFloat = 40
    private static let resting = 100

    var body: some View {
        GeometryReader { geo in
            let travel = max(1, geo.size.height - Self.capHeight)
            Canvas { context, size in
                draw(&context, size: size, travel: travel)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if dragStart == nil {
                            let capTop = travel * (1 - CGFloat(level) / 127)
                            let onCap = (capTop...(capTop + Self.capHeight)).contains(drag.startLocation.y)
                            let under = 127 * (1 - (drag.startLocation.y - Self.capHeight / 2) / travel)
                            dragStart = onCap ? level : RytmParameter.clamp(Int(under.rounded()), min: 0, max: 127)
                            if !onCap { onChange(dragStart ?? level) }
                        }
                        guard abs(drag.translation.height) >= 1 else { return }
                        let scale: CGFloat = NSEvent.modifierFlags.contains(.shift) ? 0.25 : 1
                        let moved = Int((-drag.translation.height / travel * 127 * scale).rounded())
                        onChange(RytmParameter.clamp((dragStart ?? level) + moved, min: 0, max: 127))
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .simultaneousGesture(TapGesture(count: 2).onEnded { onChange(Self.resting) })
        }
        .help("Kappe ziehen, mit Shift fein, Doppelklick setzt 100")
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue("\(level)")
        .accessibilityAdjustableAction { direction in
            onChange(RytmParameter.clamp(level + (direction == .increment ? 4 : -4), min: 0, max: 127))
        }
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, travel: CGFloat) {
        let middle = size.width / 2
        let capWidth = min(36, size.width - 8)
        func height(of value: CGFloat) -> CGFloat { Self.capHeight / 2 + travel * (1 - value / 127) }

        // Scale ticks on both sides of the slot.
        for step in 0...16 {
            let y = height(of: CGFloat(step) * 127 / 16)
            let long = step % 4 == 0
            let reach: CGFloat = long ? capWidth / 2 + 4 : capWidth / 2
            for side: CGFloat in [-1, 1] {
                var tick = Path()
                tick.move(to: CGPoint(x: middle + side * 8, y: y))
                tick.addLine(to: CGPoint(x: middle + side * reach, y: y))
                context.stroke(tick, with: .color(.secondary.opacity(long ? 0.6 : 0.3)), lineWidth: 1)
            }
        }

        // The slot, lit from the bottom up to the cap.
        let slot = CGRect(x: middle - 4, y: height(of: 127), width: 8, height: travel)
        context.fill(Path(roundedRect: slot, cornerRadius: 4), with: .color(.black.opacity(scheme == .dark ? 0.85 : 0.6)))
        let top = height(of: CGFloat(level))
        let lit = CGRect(x: middle - 1, y: top, width: 2, height: max(0, height(of: 0) - top))
        context.fill(Path(lit), with: .color(isMuted ? StudioSurface.slate : StudioSurface.cyan))

        // The cap: a molded block with finger ridges and a white index line.
        let cap = CGRect(x: middle - capWidth / 2, y: top - Self.capHeight / 2, width: capWidth, height: Self.capHeight)
        let shape = Path(roundedRect: cap, cornerRadius: 4)
        var shadowed = context
        shadowed.addFilter(.shadow(color: .black.opacity(0.45), radius: 4, x: 0, y: 3))
        shadowed.fill(shape, with: .color(.black))
        let body: [Color] = scheme == .dark
            ? [Color(white: 0.62), Color(white: 0.30), Color(white: 0.16), Color(white: 0.34), Color(white: 0.20)]
            : [Color(white: 0.98), Color(white: 0.80), Color(white: 0.62), Color(white: 0.86), Color(white: 0.68)]
        context.fill(shape, with: .linearGradient(Gradient(colors: body), startPoint: CGPoint(x: cap.midX, y: cap.minY),
                                                  endPoint: CGPoint(x: cap.midX, y: cap.maxY)))
        for step in [-12, -8, 8, 12] as [CGFloat] {
            let y = cap.midY + step
            context.fill(Path(CGRect(x: cap.minX + 3, y: y, width: cap.width - 6, height: 1)), with: .color(.black.opacity(0.45)))
            context.fill(Path(CGRect(x: cap.minX + 3, y: y + 1, width: cap.width - 6, height: 1)), with: .color(.white.opacity(0.35)))
        }
        context.fill(Path(CGRect(x: cap.minX, y: cap.midY - 1, width: cap.width, height: 2)),
                     with: .color(isMuted ? StudioSurface.red : scheme == .dark ? .white : .black))
        context.stroke(shape, with: .color(.black.opacity(0.55)), lineWidth: 1)
    }
}

/// A small pot with a pointer. Drag up or down.
private struct Knob: View {
    let label: String
    let parameter: RytmParameter
    let tint: Color
    var centered = false
    let onChange: (Int) -> Void

    @State private var dragStart: Int?

    private var text: String {
        guard centered else { return "\(parameter.value)" }
        let offset = parameter.value - (parameter.minValue < 0 ? 0 : 64)
        return offset == 0 ? "C" : offset < 0 ? "L\(-offset)" : "R\(offset)"
    }

    var body: some View {
        VStack(spacing: 0) {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) / 2 - 2
                let start = 135.0, sweep = 270.0
                let angle = start + sweep * parameter.normalized
                func arc(_ from: Double, _ to: Double) -> Path {
                    var path = Path()
                    path.addArc(center: center, radius: radius, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
                    return path
                }
                context.stroke(arc(start, start + sweep), with: .color(StudioSurface.encoderRingTrack), lineWidth: 2)
                let zero = centered ? start + sweep / 2 : start
                context.stroke(arc(min(zero, angle), max(zero, angle)), with: .color(tint), lineWidth: 2)
                let body = Path(ellipseIn: CGRect(x: center.x - radius + 4, y: center.y - radius + 4,
                                                  width: (radius - 4) * 2, height: (radius - 4) * 2))
                context.fill(body, with: .linearGradient(Gradient(colors: [Color(white: 0.55), Color(white: 0.18)]),
                                                         startPoint: CGPoint(x: center.x, y: center.y - radius),
                                                         endPoint: CGPoint(x: center.x, y: center.y + radius)))
                let radians = angle * .pi / 180
                var pointer = Path()
                pointer.move(to: center)
                pointer.addLine(to: CGPoint(x: center.x + cos(radians) * (radius - 4), y: center.y + sin(radians) * (radius - 4)))
                context.stroke(pointer, with: .color(.white), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            .frame(width: 32, height: 32)
            Text("\(label) \(text)")
                .font(.studioSmall.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { drag in
                    let base = dragStart ?? parameter.value
                    dragStart = base
                    let span = CGFloat(parameter.maxValue - parameter.minValue)
                    let moved = Int((-drag.translation.height / 128 * span).rounded())
                    onChange(RytmParameter.clamp(base + moved, min: parameter.minValue, max: parameter.maxValue))
                }
                .onEnded { _ in dragStart = nil }
        )
        .simultaneousGesture(TapGesture(count: 2).onEnded { onChange(parameter.defaultValue) })
        .help("\(parameter.name): hoch oder runter ziehen, Doppelklick setzt zurück")
        .accessibilityElement()
        .accessibilityLabel(parameter.name)
        .accessibilityValue(text)
        .accessibilityAdjustableAction { direction in
            onChange(RytmParameter.clamp(parameter.value + (direction == .increment ? 4 : -4), min: parameter.minValue, max: parameter.maxValue))
        }
    }
}
