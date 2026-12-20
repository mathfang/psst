import SwiftUI
import UIKit
import CoreText
import CoreHaptics
import Accelerate

/// One short, ordered scale. Items remain in model order even when art has a gap.
struct LiquidPicker: UIViewRepresentable {
    enum Style: Equatable {
        case text, weekdays, detail, minutes, clock, binary, levels
        var dots: Bool { self == .detail || self == .levels }
        var circular: Bool { self == .minutes || self == .clock }
    }

    let items: [String]
    @Binding var selection: Int
    var style: Style = .text
    var onEditingChanged: (Bool) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduced

    func makeUIView(context: Context) -> LensView { LensView() }

    func updateUIView(_ view: LensView, context: Context) {
        view.onSelect = { selection = $0 }
        view.onEdit = onEditingChanged
        view.configure(items, style: style, selection: selection, reduced: reduced)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LensView, context: Context) -> CGSize? {
        let minimum: CGFloat = style.circular || style.dots ? 300 : 255
        let height = proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? minimum
        return CGSize(width: proposal.width ?? 360, height: max(minimum, height))
    }

    final class LensView: UIView {
        var onSelect: (Int) -> Void = { _ in }
        var onEdit: (Bool) -> Void = { _ in }
        private var items = [String]()
        private var style = Style.text
        private var shapes = [LensShape]()
        private var slots = [Int]()
        private var selected = 0
        private var reduced = false
        private var dragging = false
        private var stops = [CGPoint]()
        private var focus: CGFloat = 0
        private var wake: CGFloat = 0
        private var pressure: CGFloat = 0
        private var velocity: CGFloat = 0
        private var switchVelocity: CGFloat = 0
        private var link: CADisplayLink?
        private var lastFrame: CFTimeInterval = 0
        // A deferred voice choice can be restored without highlighting either answer.
        private var target: CGFloat { slots.indices.contains(selected) ? CGFloat(slots[selected]) : 0.5 }
        private var lastSlot: CGFloat { CGFloat(shapes.count - 1) }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isOpaque = false
            contentMode = .redraw
            isAccessibilityElement = true
            accessibilityTraits = .adjustable
            let press = UILongPressGestureRecognizer(target: self, action: #selector(track))
            press.minimumPressDuration = 0
            addGestureRecognizer(press)
        }

        required init?(coder: NSCoder) { fatalError() }

        func configure(_ values: [String], style: Style, selection: Int, reduced: Bool) {
            let reset = items != values || self.style != style
            if reset {
                self.style = style
                items = values
                var titles = style == .binary ? Array(values.prefix(2)) : values
                slots = titles.indices.map { style == .weekdays && $0 > 0 ? $0 + 1 : $0 }
                if style == .weekdays && titles.count > 1 { titles.insert("Tuesday", at: 1) }
                shapes = titles.enumerated().map { i, title in
                    if style.dots {
                        return LensShape(dots: style == .detail && titles.count == 3 ? 2 * i + 1 : i + 1)
                    }
                    return LensShape(text: style == .minutes ? String(title.prefix(while: \.isNumber)) : title.lowercased(), rounded: style == .binary)
                }
            }
            self.reduced = reduced
            selected = min(max(selection, 0), max(0, items.count - 1))
            accessibilityValue = items.isEmpty ? nil : items[selected]
            guard !items.isEmpty else { stop(); setNeedsDisplay(); return }
            if reset || reduced || window == nil {
                focus = target
                wake = focus
                pressure = 0
                switchVelocity = 0
                velocity = 0
                setNeedsDisplay()
            } else if !dragging && focus != target {
                start()
            }
        }

        override func accessibilityIncrement() { choose(selected + 1) }
        override func accessibilityDecrement() { choose(selected - 1) }

        private func choose(_ index: Int) {
            guard items.indices.contains(index), index != selected else { return }
            selected = index
            accessibilityValue = items[index]
            onSelect(index)
        }

        // The same projected centers drive hit testing and drawing. Project onto
        // the closest segment, including the near-horizontal end of the dial.
        private func position(at point: CGPoint) -> CGFloat {
            var nearest = CGFloat.infinity
            var result = target
            for i in stops.indices.dropFirst() {
                let a = stops[i - 1]
                let b = stops[i]
                let dx = style.circular ? b.x - a.x : 0, dy = b.y - a.y
                let dot = (point.x - a.x) * dx + (point.y - a.y) * dy
                let t = min(1, max(0, dot / max(1, dx * dx + dy * dy)))
                let distance = hypot(style.circular ? point.x - a.x - t * dx : 0, point.y - a.y - t * dy)
                if distance < nearest { nearest = distance; result = CGFloat(i - 1) + t }
            }
            return result
        }

        private func touchCenter(_ index: Int, x: CGFloat) -> CGPoint {
            var p = center(CGFloat(index))
            if !reduced && style != .binary && !style.circular && !style.dots {
                // Follow the tilted baseline even at the far end of a long word.
                let tilt = textAngle(tanh((focus - CGFloat(index)) / 1.46))
                p.y += min(max(0, x - p.x), 164 * unit) * tan(tilt)
            }
            return p
        }

        private func textAngle(_ t: CGFloat) -> CGFloat {
            0.09 + 0.255 * t
        }

        @objc private func track(_ gesture: UILongPressGestureRecognizer) {
            guard !items.isEmpty, !bounds.isEmpty else { return }
            switch gesture.state {
            case .began, .changed, .ended:
                let first = gesture.state == .began
                if first {
                    // Freeze the initial geometry in window coordinates. Moving the
                    // lens or wrapping the prompt must never move a stationary finger.
                    let x = gesture.location(in: self).x
                    stops = shapes.indices.map { convert(touchCenter($0, x: x), to: nil) }
                    dragging = true
                    onEdit(true)
                }
                let raw = position(at: gesture.location(in: nil))
                guard let next = slots.indices.min(by: {
                    abs(CGFloat(slots[$0]) - raw) < abs(CGFloat(slots[$1]) - raw)
                }) else { return }
                let gap = abs(raw - target) - abs(raw - CGFloat(slots[next]))
                if first && next == selected { SliderHaptics.shared.land() }
                if first || gap > (style == .binary ? 0.065 : 0.12) { choose(next) }
                if reduced { focus = target; wake = target }
                else if style != .binary {
                    focus = raw
                    if first { wake = focus }
                }
                setNeedsDisplay()
                start()
                if gesture.state == .ended { finish() }
            case .cancelled, .failed: finish()
            default: break
            }
        }

        private func finish() {
            guard dragging else { return }
            dragging = false
            stops.removeAll(keepingCapacity: true)
            onEdit(false)
            start()
        }

        private func start() {
            guard link == nil, window != nil, !reduced else { return }
            let clock = CADisplayLink(target: self, selector: #selector(tick))
            let fps = Float(window?.screen.maximumFramesPerSecond ?? 60)
            clock.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, fps), maximum: fps, preferred: fps)
            lastFrame = CACurrentMediaTime()
            clock.add(to: .main, forMode: .common)
            link = clock
        }

        private func stop() {
            link?.invalidate()
            link = nil
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { finish(); stop() }
            else { SliderHaptics.shared.prepare() }
        }

        @objc private func tick(_ clock: CADisplayLink) {
            guard !items.isEmpty else { stop(); return }
            let dt = CGFloat(max(0, min(0.05, clock.targetTimestamp - lastFrame)))
            lastFrame = clock.targetTimestamp
            let goal: CGFloat = dragging ? 1 : 0
            // Substep the pressure spring so dropped frames don't change its damping.
            let steps = max(1, Int(ceil(dt * 180)))
            for _ in 0..<steps {
                let h = dt / CGFloat(steps)
                velocity += ((goal - pressure) * 820 - 38 * velocity) * h
                pressure += velocity * h
                if style == .binary {
                    switchVelocity += (1050 * (target - focus) - 37 * switchVelocity) * h
                    focus += switchVelocity * h
                }
            }
            if !dragging && style != .binary { focus += (target - focus) * (1 - exp(-dt / 0.058)) }
            wake += (focus - wake) * (1 - exp(-dt / 0.088))
            if reduced || (abs(pressure - goal) < 0.001 && abs(velocity) < 0.02 &&
                           abs(wake - focus) < 0.001 && ((dragging && style != .binary) || abs(focus - target) < 0.001) && abs(switchVelocity) < 0.02) {
                if !dragging { focus = target }
                wake = focus
                pressure = reduced ? 0 : goal
                switchVelocity = 0
                velocity = 0
                stop()
            }
            setNeedsDisplay()
        }

        private var unit: CGFloat { min(bounds.width / 365, bounds.height / (style.circular ? 488 : style.dots ? 430 : 390)) }

        // Interpolate between the full design range and a compact set.
        // Count actual art positions, including the unavailable weekday.
        private var compactness: CGFloat {
            let full: CGFloat = style.circular ? 12 : 5
            let short: CGFloat = style.circular ? 4 : 3
            return min(1, max(0, (full - CGFloat(shapes.count)) / (full - short)))
        }

        private func angle(_ slot: CGFloat) -> CGFloat {
            let sign: CGFloat = style == .clock ? 1 : -1
            // Two-digit labels need more arc length than single digits.
            let fraction = style == .clock && lastSlot == 11
                ? (slot + 0.46 * max(0, slot - 8)) / 12.38
                : slot / max(1, lastSlot)
            // Reserve angular space around the lens while keeping both ends on the arc.
            let spread: CGFloat = reduced ? 0 : (0.16 + 0.13 * pressure) / max(1, lastSlot / 8)
            let a = tanh(-focus / 1.55), b = tanh((lastSlot - focus) / 1.55)
            let bow = tanh((slot - focus) / 1.55) - a - fraction * (b - a)
            let sweep = 2.16 - 0.10 * compactness
            return 0.47 + sign * ((fraction - 0.5) * sweep + spread * bow)
        }

        private func center(_ slot: CGFloat) -> CGPoint {
            let u = unit
            if style.circular {
                let theta = angle(slot)
                // Short dials keep the sweep and pull the endpoints closer on a smaller radius.
                let peak = 1 - pow(tanh((slot - focus) / 0.9), 2)
                let lift = reduced ? 0 : (12 + 14 * pressure) * peak
                let radius = 249 - (81 - lift) * compactness
                return CGPoint(x: bounds.midX + u * (radius * cos(theta) - 119 + 26 * compactness),
                               y: bounds.midY + u * (radius * sin(theta) - 43 + 9 * compactness))
            }
            let d = focus - slot
            let t = reduced ? 0 : tanh(d / 1.48)
            if style == .binary {
                return CGPoint(x: bounds.midX, y: bounds.midY + (0.5 - slot) * 164 * u)
            }
            if style.dots {
                let pitch = min(79 + 7 * compactness, 315 / max(1, lastSlot))
                return CGPoint(x: bounds.midX + u * (12 * t + 6 * t * t),
                               y: bounds.midY + u * ((lastSlot / 2 - slot) * pitch + (13 + 17 * pressure) * t))
            }
            let pitch = min(39, 140 / max(1, lastSlot))
            let leading = -112 - 5 * t + 2 * t * t - 5 * pressure * (1 - t * t)
            return CGPoint(x: bounds.midX + u * leading,
                           y: bounds.midY + u * ((lastSlot / 2 - slot) * pitch + (24 + 16 * pressure) * t - 29))
        }

        override func draw(_ rect: CGRect) {
            guard let context = UIGraphicsGetCurrentContext(), !items.isEmpty else { return }
            for index in shapes.indices.sorted(by: { abs(CGFloat($0) - focus) > abs(CGFloat($1) - focus) }) {
                let shape = shapes[index]
                let slot = CGFloat(index)
                let p = center(slot)
                let d = focus - slot
                let t = tanh(d / (style == .clock ? 2.8 : 1.46))
                let trail = tanh((wake - slot) / 1.8)
                let w = reduced ? (slot == target ? CGFloat(1) : 0) : 1 - 0.84 * t * t - 0.16 * trail * trail
                let disabled = style == .weekdays && index == 1
                let tilt: CGFloat
                let size: CGFloat
                let alpha: CGFloat
                let blur: CGFloat
                let centered = style.circular || style.dots || style == .binary
                if style.circular {
                    tilt = (angle(slot) - .pi / 2) * (style == .minutes ? 0.64 : 1)
                    let large = shape.width > 0.83
                    let lift: CGFloat = large ? 17 + pressure * 8 : 22 + pressure * 13
                    let pop = (17 + 15 * pressure) * compactness * pow(w, 4)
                    size = 31 + 17 * compactness + (lift + 5 * compactness) * w + pop
                    alpha = 0.94 + 0.06 * w
                    blur = style == .minutes ? 0.72 * abs(d) : min(2.1, max(0, abs(d) - 3) * 0.28)
                } else if style == .binary {
                    let strength = max(0, 1 - abs(d))
                    tilt = 0.03 + 0.065 * d
                    size = 180
                    alpha = 0.58 + 0.42 * strength
                    blur = 0.85 + 1.5 * (1 - strength)
                } else if style.dots {
                    tilt = 0.14 + t * 0.34
                    size = (61 + (35 + 21 * pressure) * w) * (1 + 0.14 * compactness)
                    alpha = 0.21 + 0.79 * pow(w, 4)
                    blur = min(4.2, 1.3 * abs(d))
                } else {
                    tilt = textAngle(t)
                    let depth = pow(w, 1.5)
                    size = (26 + 28 * depth + pressure * 16 * depth * depth) * (1 + 0.12 * compactness)
                    alpha = disabled ? 0.105 : 0.59 + 0.41 * w
                    blur = min(2.45, max(0, abs(d) - 0.65) * 0.84)
                }

                let stretch: CGFloat = centered ? 1 : 1.13 + 0.10 * w
                let fit = centered ? unit * size : min(unit * size, (bounds.width - p.x - 12) / (shape.width * stretch))
                // Let the dial carry the curve, keeping each digit intact.
                let warp: CGFloat = style.circular ? 0 : style.dots ? 1 : 0.58
                let bend = reduced ? 0 : warp * (0.17 + 0.11 * pressure) * (1 - 0.52 * abs(t))
                let rotation = reduced ? 0 : tilt + 0.09 * tanh(wake - focus)
                let c = cos(rotation), s = sin(rotation)
                let squeeze = reduced || style.circular ? 1 : 1 - 0.21 * t * t
                // Warp the actual contours (including counters and dot edges).
                // Bulge in the middle, foreshorten the far edge and bow the baseline.
                var path = shape.project { point in
                    let q = point.x / shape.width
                    let r = 2 * q
                    let lens = 1 + bend * (0.58 - r * r - point.y * point.y)
                    let x = fit * stretch * (point.x * (1 + bend * (0.25 - 0.28 * r * r)) + (centered ? 0 : shape.width / 2))
                    let y = fit * (point.y * lens * squeeze + bend * 0.32 * r * r)
                    return CGPoint(x: p.x + c * x - s * y, y: p.y + s * x + c * y)
                }
                if style == .binary {
                    // Match the visible ink, including the descender in “yes”.
                    let box = path.boundingBoxOfPath
                    let strength = max(0, 1 - abs(d))
                    let height = unit * (138 + 15 * pressure) * (0.67 + 0.33 * strength)
                    let scale = min(height / box.height, (bounds.width - 24) / box.width)
                    var transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                                      tx: p.x - scale * box.midX, ty: p.y - scale * box.midY)
                    path = path.copy(using: &transform) ?? path
                }
                context.saveGState()
                context.setAlpha(alpha)
                context.setFillColor(UIColor.white.cgColor)
                let radius = reduced ? 0 : blur * unit
                // Include the soft edge when fitting the warped outline in the art window.
                let extent = path.boundingBoxOfPath.insetBy(dx: -2 * radius, dy: -2 * radius)
                let dx = max(0, 2 - extent.minX) + min(0, bounds.width - 2 - extent.maxX)
                let dy = max(0, 2 - extent.minY) + min(0, bounds.height - 2 - extent.maxY)
                context.translateBy(x: dx, y: dy)
                if radius < 0.25 || !drawBlurred(path, radius: radius, in: context) {
                    context.addPath(path)
                    context.fillPath()
                }
                context.restoreGState()
            }
        }

        // Rasterize only this outline's coverage, never the full picker. Two box
        // passes approximate a soft lens without relying on offscreen shadows.
        private func drawBlurred(_ path: CGPath, radius: CGFloat, in context: CGContext) -> Bool {
            let scale = min(contentScaleFactor, 2)
            let half = max(1, Int((radius * scale).rounded()))
            let kernel = UInt32(2 * half + 1)
            let pad = CGFloat(2 * half + 1) / scale
            let rect = path.boundingBoxOfPath.insetBy(dx: -pad, dy: -pad).integral
            let width = Int(rect.width * scale), height = Int(rect.height * scale)
            guard width > 0, height > 0,
                  let mask = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                       bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(),
                                       bitmapInfo: CGImageAlphaInfo.none.rawValue),
                  let pixels = mask.data else { return false }
            mask.setFillColor(gray: 0, alpha: 1)
            mask.fill(CGRect(x: 0, y: 0, width: width, height: height))
            mask.scaleBy(x: scale, y: scale)
            mask.translateBy(x: -rect.minX, y: -rect.minY)
            mask.setFillColor(gray: 1, alpha: 1)
            mask.addPath(path)
            mask.fillPath()

            var coverage = vImage_Buffer(data: pixels, height: vImagePixelCount(height),
                                         width: vImagePixelCount(width), rowBytes: mask.bytesPerRow)
            var scratch = vImage_Buffer()
            guard vImageBuffer_Init(&scratch, coverage.height, coverage.width, 8, 0) == kvImageNoError else { return false }
            defer { free(scratch.data) }
            let flags = vImage_Flags(kvImageEdgeExtend)
            guard vImageBoxConvolve_Planar8(&coverage, &scratch, nil, 0, 0, kernel, kernel, 0, flags) == kvImageNoError,
                  vImageBoxConvolve_Planar8(&scratch, &coverage, nil, 0, 0, kernel, kernel, 0, flags) == kvImageNoError,
                  let image = mask.makeImage() else { return false }
            context.clip(to: rect, mask: image)
            context.fill(rect)
            return true
        }
    }
}

/// Cache the typeset glyph outlines once. The display link only updates control points.
private struct LensShape {
    let width: CGFloat
    private let outline: CGPath

    init(text: String, rounded: Bool = false) {
        var font = UIFont.systemFont(ofSize: 100, weight: .medium)
        if rounded, let descriptor = font.fontDescriptor.withDesign(.rounded) {
            font = UIFont(descriptor: descriptor, size: 100)
        }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        let path = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            let face = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
            for i in glyphs.indices {
                if let glyph = CTFontCreatePathForGlyph(face, glyphs[i], nil) {
                    path.addPath(glyph, transform: CGAffineTransform(translationX: positions[i].x, y: positions[i].y))
                }
            }
        }
        let box = path.boundingBoxOfPath
        width = max(0.1, box.width / 100)
        var transform = CGAffineTransform(a: 0.01, b: 0, c: 0, d: -0.01, tx: -box.midX / 100, ty: box.midY / 100)
        outline = path.copy(using: &transform) ?? path
    }

    init(dots: Int) {
        width = 1
        let path = CGMutablePath()
        for i in 0..<dots {
            let theta = CGFloat(i) * 2 * .pi / CGFloat(dots) - .pi / 2
            let radius: CGFloat = dots == 1 ? 0 : dots == 2 ? 0.19 : 0.335
            let x = dots == 4 ? (i.isMultiple(of: 2) ? -0.22 : 0.22) : radius * cos(theta)
            let y = dots == 4 ? (i < 2 ? -0.18 : 0.18) : radius * 0.77 * sin(theta)
            path.addEllipse(in: CGRect(x: x - 0.145, y: y - 0.105, width: 0.29, height: 0.21))
        }
        outline = path
    }

    func project(_ map: (CGPoint) -> CGPoint) -> CGPath {
        let result = CGMutablePath()
        var previous = CGPoint.zero
        outline.applyWithBlock { element in
            let p = element.pointee.points
            let kind = element.pointee.type
            defer {
                switch kind {
                case .addCurveToPoint: previous = p[2]
                case .addQuadCurveToPoint: previous = p[1]
                case .addLineToPoint, .moveToPoint: previous = p[0]
                default: break
                }
            }
            switch kind {
            case .moveToPoint: result.move(to: map(p[0]))
            case .addLineToPoint:
                // Long straight edges need intermediate samples to follow the lens.
                let end = p[0]
                let delta = CGPoint(x: end.x - previous.x, y: end.y - previous.y)
                let steps = max(1, Int(ceil(hypot(delta.x, delta.y) * 7)))
                for i in 1...steps {
                    let f = CGFloat(i) / CGFloat(steps)
                    result.addLine(to: map(CGPoint(x: previous.x + f * delta.x, y: previous.y + f * delta.y)))
                }
            case .addQuadCurveToPoint: result.addQuadCurve(to: map(p[1]), control: map(p[0]))
            case .addCurveToPoint: result.addCurve(to: map(p[2]), control1: map(p[0]), control2: map(p[1]))
            case .closeSubpath: result.closeSubpath()
            @unknown default: break
            }
        }
        return result
    }
}

@MainActor final class SliderHaptics {
    static let shared = SliderHaptics()
    private var engine: CHHapticEngine?
    private var player: CHHapticPatternPlayer?
    private let fallback = UIImpactFeedbackGenerator(style: .heavy)

    func prepare() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { fallback.prepare(); return }
        guard engine == nil else { return }
        do {
            let motor = try CHHapticEngine()
            motor.playsHapticsOnly = true
            motor.isAutoShutdownEnabled = true
            motor.resetHandler = { [weak self] in
                Task { @MainActor in self?.engine = nil; self?.player = nil }
            }
            try motor.start()
            let strike = CHHapticEvent(eventType: .hapticTransient, parameters: [
                .init(parameterID: .hapticIntensity, value: 1),
                .init(parameterID: .hapticSharpness, value: 0.16)
            ], relativeTime: 0)
            let body = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                .init(parameterID: .hapticIntensity, value: 0.78),
                .init(parameterID: .hapticSharpness, value: 0.04),
                .init(parameterID: .decayTime, value: 0.07),
                .init(parameterID: .sustained, value: 0)
            ], relativeTime: 0.006, duration: 0.078)
            player = try motor.makePlayer(with: CHHapticPattern(events: [strike, body], parameters: []))
            engine = motor
        } catch { fallback.prepare() }
    }

    func land() {
        prepare()
        if let engine, let player {
            do {
                try engine.start()
                try player.start(atTime: CHHapticTimeImmediate)
                return
            } catch { self.engine = nil; self.player = nil }
        }
        fallback.impactOccurred(intensity: 1)
    }
}
