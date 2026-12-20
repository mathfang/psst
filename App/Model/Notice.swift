import Foundation

/// One thing that needs Matthew: a message, an invite, a question.
/// Text marks its highlighted words with [brackets]: "[Olenka] can't make it…".
struct Notice: Identifiable, Hashable {
    enum Question: Hashable {
        /// Pick one option per slot, in order ("Monday", then "afternoon").
        /// `confirmation` fills {0}, {1}… with the picks.
        case pick(slots: [[String]], confirmation: String)
        /// Answer yes or no. Each answer has the line shown while it is carried out.
        case yesNo(yes: String, no: String)
    }

    let id: String
    let prompt: String
    let accent: NoticeAccent
    let isUrgent: Bool
    let question: Question
}
