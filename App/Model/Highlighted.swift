import SwiftUI

/// Turns "[Olenka] can't make it" into text whose bracketed words take the accent color.
enum Highlighted {
    static func attributed(_ template: String, accent: Color) -> AttributedString {
        var result = AttributedString()
        var buffer = ""
        var isHighlighted = false

        func flush() {
            guard !buffer.isEmpty else { return }
            var piece = AttributedString(buffer)
            if isHighlighted { piece.foregroundColor = accent }
            result += piece
            buffer = ""
        }

        for character in template {
            switch character {
            case "[": flush(); isHighlighted = true
            case "]": flush(); isHighlighted = false
            default: buffer.append(character)
            }
        }
        flush()
        return result
    }

    /// Replaces {0}, {1}… with the given words.
    static func fill(_ template: String, with words: [String]) -> String {
        words.enumerated().reduce(template) { text, word in
            text.replacingOccurrences(of: "{\(word.offset)}", with: word.element)
        }
    }
}
