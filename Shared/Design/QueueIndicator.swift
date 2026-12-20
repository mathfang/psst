import SwiftUI

/// One queue mark: circle, diamond or square.
struct ShapeGlyph: View {
    let shape: NoticeShape
    var color: Color = Palette.ink
    var size: CGFloat = 14

    var body: some View {
        Group {
            switch shape {
            case .circle:
                Circle().fill(color).frame(width: size, height: size)
            case .square:
                Rectangle().fill(color).frame(width: size, height: size)
            case .diamond:
                Rectangle().fill(color)
                    .frame(width: size * 0.89, height: size * 0.89)
                    .rotationEffect(.degrees(45))
            }
        }
        // The diamond's diagonal is 1.26x the size, so every mark gets that box and the row spaces evenly.
        .frame(width: size * 1.26, height: size * 1.26)
    }
}

/// The row of marks that shows what is waiting.
struct QueueIndicator: View {
    let items: [QueueItem]
    var glyphSize: CGFloat = 14

    var body: some View {
        HStack(spacing: glyphSize * 0.3) {
            ForEach(items.suffix(3)) { item in
                ShapeGlyph(shape: item.shape, color: Palette.color(for: item.accent), size: glyphSize)
                    .transition(.scale.combined(with: .opacity))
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
        }
    }
}
