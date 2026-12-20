import Foundation

protocol NoticeProvider: Sendable {
    var notices: [Notice] { get }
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
               details: ["Crit starts at 4.", "Crit starts at 4, an hour later than planned.",
                         "Crit moved from 3 to 4. Room 12. Bring your prototype."]),
        Notice(id: .tone, prompt: "Maya asked if you can [review her portfolio] tonight.",
               accent: .decision, urgent: false, fields: [.init(["Direct", "Casual", "Warm"], start: 1)],
               details: ["I’ll take a look tonight.", "Sure, I’ll take a look tonight!", "I’d love to! I’ll look tonight."]),
        Notice(id: .priority, prompt: "[Studio chat] is busy. What should get through during dinner?",
               accent: .decision, urgent: false, fields: [.init(["Nothing", "Mentions", "Everything"], start: 1)],
               details: ["Keep it all for later.", "Only if someone tags me.", "Let every message through."])
    ]
}

/// Only a timing simulation. No recipient, account or outbound API is available here.
struct SimulatedPerformer {
    func perform() async throws { try await Task.sleep(for: .milliseconds(950)) }
}
