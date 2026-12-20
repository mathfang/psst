import SwiftUI

/// The screen supplies the destination. One layer keeps each scenario alive
/// across home, call, and the transition to the final receipt.
struct QueueBounds: PreferenceKey {
    static var defaultValue: [CallSession.Phase: Anchor<CGRect>] { [:] }
    static func reduce(value: inout Value, nextValue: () -> Value) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

struct QueueArtwork: View {
    let items: [Scenario]
    let home: Bool
    let bounds: CGRect?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.54, bounce: 0.43)))
    private var finger: CGPoint?

    var body: some View {
        let area = bounds ?? .zero
        let slots = Slot.layout(count: items.count)
        let entries = Array(zip(items, slots).enumerated())
        let unit = min(area.width / 360, area.height / 480)
        let lens = finger ?? slots.first?.center(in: area.size, unit: unit) ?? .zero
        ZStack(alignment: .topLeading) {
            if home && !reduced {
                Color.clear
                    .frame(width: area.width, height: area.height)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).updating($finger) { drag, point, transaction in
                        transaction.animation = .interactiveSpring(response: 0.22, dampingFraction: 0.65)
                        point = drag.location
                    })
                    .position(x: area.midX, y: area.midY)
            }
            ForEach(entries, id: \.element.0) { index, entry in
                let (item, slot) = entry
                let center = slot.center(in: area.size, unit: unit)
                let delta = finger.map { CGSize(width: ($0.x - center.x) / max(1, unit * 95),
                                                height: ($0.y - center.y) / max(1, unit * 95)) } ?? .zero
                let distance = hypot(delta.width, delta.height)
                let focus = home && finger != nil ? 1 - pow(tanh(distance), 2) : 0
                let pull = CGSize(width: delta.width * focus * 0.65, height: delta.height * focus * 0.65)
                let scale = unit * (1 + focus * 0.16)
                let dot = min(14, area.height)
                let width = home ? slot.width * scale : dot
                let height = home ? slot.height * scale : dot
                // Both blur masks need to cover the rotated, stretched outline
                // plus the soft edge, even when the narrow axis swings around.
                let diameter = home ? max(width, height) * 1.6 + 32 * unit : dot + 4
                let offset = CGSize(width: lens.x - center.x, height: lens.y - center.y)
                Blob(outline: item.shape.outline, expansion: home ? 1 : 0, pull: pull)
                    .colorMultiply(item.screenColor)
                    .frame(width: width, height: height)
                    .rotationEffect(.degrees(home ? slot.angle + 32 * pull.width : 0))
                    .frame(width: diameter, height: diameter)
                    .modifier(LensBlur(offset: offset, unit: home ? unit : 0))
                    .opacity(home || index == 0 ? 1 : 0.48)
                    .position(x: home ? area.minX + center.x : area.minX + 7 + CGFloat(index) * 22,
                              y: home ? area.minY + center.y : area.midY)
                    .transition(.queueMark)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(reduced ? nil : .easeInOut(duration: 0.28), value: items)
        .animation(reduced ? nil : .smooth(duration: 0.44), value: home)
        .accessibilityHidden(true)
    }
}

/// Compositions in a 360 × 480 artboard. The first item gets the most space.
private struct Slot {
    let x, y, width, height, angle: CGFloat
    init(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ angle: CGFloat) {
        self.x = x; self.y = y; self.width = width; self.height = height; self.angle = angle
    }

    func center(in size: CGSize, unit: CGFloat) -> CGPoint {
        CGPoint(x: (x - 180) * unit + size.width / 2,
                y: (y - 240) * unit + size.height / 2)
    }

    static func layout(count: Int) -> [Slot] {
        switch count {
        case 0: return []
        case 1: return [Slot(180, 228, 229, 205, -19)]
        case 2: return [Slot(132, 133, 187, 167, -23), Slot(237, 333, 159, 183, 18)]
        case 3: return [Slot(138, 122, 193, 149, -29), Slot(98, 316, 138, 117, 19),
                        Slot(271, 360, 114, 173, -14)]
        case 4: return [Slot(147, 194, 166, 154, -17), Slot(249, 66, 105, 88, 30),
                        Slot(282, 303, 107, 136, 24), Slot(111, 376, 133, 103, 31)]
        case 5: return [Slot(161, 221, 159, 155, -28), Slot(120, 69, 113, 88, -19),
                        Slot(288, 139, 96, 112, 36), Slot(256, 371, 143, 104, -39),
                        Slot(73, 339, 105, 86, 42)]
        default: return [Slot(174, 217, 136, 114, -27), Slot(135, 73, 125, 86, -21),
                         Slot(285, 136, 104, 90, 42), Slot(276, 324, 112, 99, 99),
                         Slot(122, 400, 147, 89, 22), Slot(51, 264, 106, 67, -71)]
        }
    }
}

/// Blend the sharp and soft passes in complementary radial masks. The
/// focal point is shared across every blob, so even a single edge falls off.
struct LensBlur: ViewModifier, Animatable {
    var offset: CGSize
    var unit: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGSize.AnimatableData> {
        get { .init(unit, offset.animatableData) }
        set { unit = newValue.first; offset.animatableData = newValue.second }
    }

    func body(content: Content) -> some View {
        ZStack {
            content.mask { falloff(soft: false) }
            content.blur(radius: 4.8 * unit)
                .mask { falloff(soft: true) }
                .blendMode(.plusLighter)
        }
        .compositingGroup()
    }

    private func falloff(soft: Bool) -> some View {
        GeometryReader { proxy in
            let center = UnitPoint(x: 0.5 + offset.width / max(1, proxy.size.width),
                                   y: 0.5 + offset.height / max(1, proxy.size.height))
            let radius = max(1, unit * 228)
            RadialGradient(colors: soft ? [.clear, .white.opacity(0.22), .white]
                                        : [.white, .white.opacity(0.78), .clear],
                           center: center, startRadius: radius * 0.33, endRadius: radius)
        }
    }
}

struct Blob: View, Animatable {
    let outline: (CGRect, CGFloat, CGSize) -> Path
    var expansion: CGFloat
    var pull: CGSize

    var animatableData: AnimatablePair<CGFloat, CGSize.AnimatableData> {
        get { .init(expansion, pull.animatableData) }
        set { expansion = newValue.first; pull.animatableData = newValue.second }
    }

    // A fixed tile keeps the grain attached to the silhouette while it moves.
    private static let grain: [Image] = [170, 70, 17].map { coverage in
        var seed: UInt32 = 173
        let alpha = (0..<(128 * 128)).map { _ -> UInt8 in
            seed = seed &* 1664525 &+ 1013904223
            return Int(seed >> 24) < coverage ? 255 : 0
        }
        let pixels = alpha.flatMap { [$0, $0, $0, $0] }
        let image = CGImage(width: 128, height: 128, bitsPerComponent: 8, bitsPerPixel: 32,
                            bytesPerRow: 512, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                            provider: CGDataProvider(data: Data(pixels) as CFData)!, decode: nil,
                            shouldInterpolate: false, intent: .defaultIntent)!
        return Image(decorative: image, scale: 2).interpolation(.none)
    }

    var body: some View {
        // Canvas clips before rotation and blur. Grow its backing area while
        // keeping the original drawing rect and gesture coordinates unchanged.
        let bleed = 2 + 70 * expansion
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: bleed, dy: bleed)
            let bend = 0.055 + 0.09 * expansion
            let edge = min(rect.width, rect.height) * 0.022 * expansion
            let core = outline(rect.insetBy(dx: edge, dy: edge), bend, pull)
            context.fill(core, with: .color(.white))
            if edge > 0.05 {
                for i in 1...3 {
                    context.stroke(core, with: .tiledImage(Self.grain[i - 1], origin: CGPoint(x: i * 7, y: 0)),
                                   lineWidth: edge * CGFloat(i) * 1.45)
                }
                context.opacity = 0.046
                context.blendMode = .destinationOut
                context.fill(core, with: .tiledImage(Self.grain[1]))
            }
        }
        .padding(-bleed)
    }
}
