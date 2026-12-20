import Foundation

enum Scenario: String, Codable, CaseIterable, Identifiable {
    case schedule, decision, snooze, briefing, tone, priority
    var id: String { rawValue }
}

struct Notice: Identifiable, Hashable {
    let id: Scenario
    let prompt: String
    let accent: NoticeAccent
    let urgent: Bool
    let fields: [Field]
    let details: [String]

    struct Field: Hashable {
        let options: [String]
        let initial: Int
        init(_ options: [String], start: Int = 0) {
            precondition(options.indices.contains(start))
            self.options = options
            self.initial = start
        }
    }

    var needsReview: Bool { [.schedule, .decision, .tone].contains(id) }
    static let review = Field(["Edit", "Send", "Later"], start: 1)
}

struct Draft: Codable, Equatable {
    var field = 0
    var choices: [Int]
    var review: Int?

    init(_ notice: Notice) { choices = notice.fields.map(\.initial) }

    func valid(for notice: Notice) -> Bool {
        notice.fields.indices.contains(field) && choices.count == notice.fields.count &&
        zip(notice.fields, choices).allSatisfy { $0.options.indices.contains($1) } &&
        (review.map { Notice.review.options.indices.contains($0) && notice.needsReview } ?? true)
    }

    func values(_ notice: Notice) -> [String] {
        zip(notice.fields, choices).map { $0.options[$1] }
    }

    func options(_ notice: Notice) -> [String] {
        review == nil ? notice.fields[field].options : Notice.review.options
    }
    var index: Int { review ?? choices[field] }

    func detail(_ notice: Notice) -> String {
        let value = values(notice)
        switch notice.id {
        case .schedule: return "Email [Olenka]\n“Does \(value[0]) \(value[1]) work for you?”"
        case .decision: return "Text [Advait]\n“\(choices[0] == 1 ? "Yes, 7 works!" : "Sorry, I can’t make 7.")”"
        case .tone: return "Reply to [Maya]\n“\(notice.details[choices[0]])”"
        case .snooze: return "Reminder in [\(value[0])]."
        case .priority: return "[\(value[0])] during dinner."
        case .briefing: return "Briefing complete."
        }
    }

    mutating func select(_ newIndex: Int) {
        if review != nil { review = newIndex } else { choices[field] = newIndex }
    }

    enum Result { case changed, finish, deferItem }
    mutating func confirm(_ notice: Notice) -> Result {
        if let action = review {
            if action == 0 {
                review = nil
                field = 0
                return .changed
            }
            return action == 2 ? .deferItem : .finish
        }
        if notice.id == .decision && index == 2 { return .deferItem }
        if field + 1 < notice.fields.count {
            field += 1
            return .changed
        }
        if notice.needsReview {
            review = Notice.review.initial
            return .changed
        }
        return .finish
    }
}

extension String {
    var spoken: String {
        replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")
    }
}
