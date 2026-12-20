import SwiftUI

/// Colors from the psst Figma file.
enum Palette {
    static let backdrop = Color(hex: 0x1E1E1E)
    static let surface = Color(hex: 0x2F2F2F)
    static let control = Color(hex: 0x484848)
    static let ink = Color.white
    static let quietInk = Color.white.opacity(0.45)
    static let green = Color(hex: 0x00DD00)
    static let orange = Color(hex: 0xDD5C00)

    static func color(for accent: NoticeAccent?) -> Color {
        switch accent {
        case .reply?: green
        case .decision?: orange
        case nil: ink
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}
