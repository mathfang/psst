import Foundation

enum Intent: Equatable {
    case step(Int), confirm, later, back, select(field: Int, index: Int)
    case schedule(day: Int?, period: Int?)
}

enum SpokenChoice {
    /// Only explicit phrases can confirm. A compound utterance never selects and sends.
    static func parse(_ speech: String, notice: Notice, draft: Draft) -> Intent? {
        let words = speech.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let phrase = words.joined(separator: " ")
        switch phrase {
        case "next", "plus", "more": return .step(1)
        case "previous", "minus", "less": return .step(-1)
        case "go back", "back", "edit", "cancel": return .back
        case "later", "skip", "save for later": return .later
        case "confirm", "confirm it", "done": return .confirm
        case "send", "send it": return draft.review == 1 ? .confirm : nil
        default: break
        }
        guard !words.contains(where: { ["not","don","never","instead"].contains($0) }) else { return nil }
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
