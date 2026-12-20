import Foundation

protocol NoticeProvider: Sendable {
    var notices: [Notice] { get }
}

/// Each layer adds facts. The screen shows all layers up to the selected one.
enum CritBriefing {
    static let layers = [
        "Design crit starts at 4.",
        "That’s an hour later than planned.",
        "It’s in room 12, and you’ll need your prototype."
    ]
    static let summaries = layers.indices.map { layers[...$0].joined(separator: " ") }

    static func spoken(level: Int, from previous: Int?) -> String {
        guard let previous, previous < level else { return summaries[level] }
        return layers[(previous + 1)...level].joined(separator: " ")
    }
}

struct SampleNoticeProvider: NoticeProvider {
    let notices: [Notice] = [
        Notice(id: .schedule, prompt: "[Olenka] can’t make it to Tuesday afternoon. When do you want to reschedule?",
               accent: .reply, urgent: true,
               fields: [.init(["Monday", "Wednesday", "Thursday", "Friday"]),
                        .init(["morning", "afternoon", "evening"], start: 1)], details: []),
        Notice(id: .decision, prompt: "Advait wants to call at [7, say yes?]",
               accent: .decision, urgent: false, fields: [.init(["No", "Yes", "Later"], start: 1)], details: []),
        Notice(id: .snooze, prompt: "Your ride arrives in [25 minutes]. Remind you in…",
               accent: .reply, urgent: false, fields: [.init(["5 min", "10 min", "15 min", "20 min"], start: 1)], details: []),
        Notice(id: .briefing, prompt: "[Design crit] moved. Here’s what changed.",
               accent: .reply, urgent: false, fields: [.init(["Headline", "Summary", "Details"], start: 1)],
               details: CritBriefing.summaries),
        Notice(id: .tone, prompt: "Maya asked if you can [review her portfolio] tonight.",
               accent: .decision, urgent: false, fields: [.init(["Direct", "Casual", "Warm"], start: 1)],
               details: ["I’ll take a look tonight.", "Sure, I’ll take a look tonight!", "I’d love to! I’ll look tonight."]),
        Notice(id: .priority, prompt: "[Studio chat] is busy. What should get through during dinner?",
               accent: .decision, urgent: false, fields: [.init(["Nothing", "Mentions", "Everything"], start: 1)],
               details: ["Keep it all for later.", "Only if someone tags me.", "Let every message through."])
    ]
}
