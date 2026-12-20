import SwiftUI

/// A unit outline projected through the same bowed lens at both sizes.
extension NoticeShape {
    private static let contours: [NoticeShape: [CGPoint]] = {
        let ring = (0..<96).map { step -> CGPoint in
            let angle = CGFloat(step) * .pi / 48
            return CGPoint(x: cos(angle), y: sin(angle))
        }
        let square = ring.map { p -> CGPoint in
            let r = pow(pow(abs(p.x), 5) + pow(abs(p.y), 5), -0.2)
            return CGPoint(x: p.x * r, y: p.y * r)
        }
        // Round the corners while leaving three long, legible sides.
        let corners = [CGPoint(x: 0, y: -1.44), CGPoint(x: 1.32, y: 0.94), CGPoint(x: -1.32, y: 0.94)]
        var triangle = [CGPoint]()
        for i in corners.indices {
            let a = corners[i], b = corners[(i + 1) % 3], c = corners[(i + 2) % 3]
            for step in 0..<32 {
                let t = CGFloat(step % 16) / 16
                let u = step < 16 ? 0.24 + t * 0.52 : 1 - 0.24 * (1 - t) * (1 - t)
                let v = step < 16 ? 0 : 0.24 * t * t
                triangle.append(CGPoint(x: a.x * (1 - u) + b.x * (u - v) + c.x * v,
                                        y: a.y * (1 - u) + b.y * (u - v) + c.y * v))
            }
        }
        return [.square: square, .circle: ring, .triangle: triangle]
    }()

    func outline(in rect: CGRect, bend: CGFloat, pull: CGSize = .zero) -> Path {
        var path = Path()
        for (i, p) in Self.contours[self, default: []].enumerated() {
            let x = p.x, y = p.y
            let lens = 1 + bend * (1.08 - x * x - y * y)
            let weight = 0.5 + 0.5 * (x * pull.width + y * pull.height)
            let dx = x * lens + bend * 0.48 * x * y + pull.width * weight
            let dy = y * lens + bend * 0.36 * (x * x - 0.5) + pull.height * weight
            let point = CGPoint(x: rect.midX + rect.width * dx / 2,
                                y: rect.midY + rect.height * dy / 2)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

struct ShapeGlyph: View {
    let shape: NoticeShape
    var color: Color = Palette.ink
    var size: CGFloat = 14

    var body: some View {
        shape.outline(in: CGRect(x: 0, y: 0, width: size, height: size), bend: 0.055)
            .fill(color)
            .frame(width: size, height: size)
    }
}

private struct MarkFade: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        content.blur(radius: radius)
    }
}

extension AnyTransition {
    static var queueMark: AnyTransition {
        .modifier(active: MarkFade(radius: 6), identity: MarkFade(radius: 0))
            .combined(with: .opacity)
    }
}

/// The row of marks that shows what is waiting.
struct QueueIndicator: View {
    let items: [QueueItem]
    var glyphSize: CGFloat = 14

    var body: some View {
        HStack(spacing: glyphSize * 0.3) {
            ForEach(items) { item in
                ShapeGlyph(shape: item.shape, color: Palette.color(for: item.accent), size: glyphSize)
                    .transition(.queueMark)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(items.count) waiting")
    }
}

/// The queue, or "Empty plate!" when nothing waits.
struct QueueOrEmpty: View {
    let items: [QueueItem]
    var glyphSize: CGFloat = 14

    var body: some View {
        if items.isEmpty {
            Text("Empty plate!")
                .font(.system(size: glyphSize * 0.93, weight: .medium))
                .foregroundStyle(Palette.quietInk)
        } else {
            QueueIndicator(items: items, glyphSize: glyphSize)
                .transition(.queueMark)
        }
    }
}
