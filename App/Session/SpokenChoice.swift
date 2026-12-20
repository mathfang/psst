import Foundation

enum Intent: Equatable {
    case step(Int), confirm, later, back, select(field: Int, index: Int)
    case schedule(day: Int?, period: Int?)
}

enum SpokenChoice {
    /// Match the whole utterance. Corrections can change a selection, never commit it.
    static func parse(_ speech: String, notice: Notice, draft: Draft) -> Intent? {
        let words = speech.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let phrase = words.joined(separator: " ")
        guard !speech.contains("?"), !words.contains(where: {
            ["wait", "stop", "hold", "not", "don", "dont", "never", "unless", "maybe", "but"].contains($0)
        }) else { return nil }
        switch phrase {
        case "next", "plus", "more": return .step(1)
        case "previous", "minus", "less": return .step(-1)
        case "go back", "back", "edit", "cancel": return .back
        case "later", "skip", "save for later": return .later
        case "confirm", "confirm it", "done", "yes", "yeah", "yep", "yup", "sure", "okay", "ok",
             "yes please", "yeah please", "please do", "that works", "that works for me", "works for me",
             "sounds good", "sounds good to me", "looks good", "perfect", "go ahead", "do it",
             "that s good", "that s right", "that s fine", "that s perfect", "let s do it",
             "yeah that works", "yes that works", "yeah sounds good", "yes sounds good",
             "okay sounds good", "ok sounds good", "yes go ahead", "yeah go ahead", "absolutely":
            return .confirm
        case "send", "send it", "send that", "please send it", "yes send it", "yeah send it",
             "go ahead and send it", "send it please", "ok send it", "okay send it":
            guard notice.isReply, draft.field == notice.fields.count - 1,
                  !(notice.id == .decision && draft.index == 2) else { return nil }
            return .confirm
        default: break
        }
        func match(_ field: Int) -> Int? {
            let options = notice.fields[field].options
            return words.reversed().compactMap { word in
                options.firstIndex { $0.lowercased() == word }
            }.first
        }
        if notice.id == .schedule {
            let day = match(0), time = match(1)
            return day == nil && time == nil ? nil : .schedule(day: day, period: time)
        }
        if notice.id == .snooze {
            let numbers = ["five":"5", "ten":"10", "fifteen":"15", "twenty":"20"]
            for word in words.reversed() {
                if let i = notice.fields[0].options.firstIndex(of: "\(numbers[word] ?? word) min") {
                    return .select(field: 0, index: i)
                }
            }
        }
        let aliases = ["warmer":"Warm", "shorter":"Headline", "longer":"Details", "yeah":"Yes", "nope":"No"]
        if let i = match(0) ?? words.last.flatMap({ aliases[$0] }).flatMap({ notice.fields[0].options.firstIndex(of: $0) }) {
            return .select(field: 0, index: i)
        }
        return nil
    }
}
