import Foundation

/// Where notices come from. Swap the sample for mail, messages and calendar.
protocol NoticeProvider: Sendable {
    func pendingNotices() async -> [Notice]
}

/// Carries out an answer: sends the email, texts the yes.
protocol ActionPerformer: Sendable {
    func perform(_ summary: String, for notice: Notice) async
}

/// The two notices from the Figma file.
struct SampleNoticeProvider: NoticeProvider {
    func pendingNotices() async -> [Notice] {
        [
            Notice(
                id: "olenka",
                prompt: "[Olenka] can’t make it to Tuesday afternoon. When do you want to reschedule?",
                accent: .reply,
                isUrgent: true,
                question: .pick(
                    slots: [["Monday", "Wednesday", "Thursday", "Friday"], ["afternoon", "morning", "evening"]],
                    confirmation: "Sending email to meet [Olenka {0} {1}]."
                )
            ),
            Notice(
                id: "advait",
                prompt: "Advait wants to call at [7, say yes?]",
                accent: .decision,
                isUrgent: false,
                question: .yesNo(yes: "[Saying yes] through a text.", no: "[Saying no] through a text.")
            ),
            Notice(
                id: "newsletter",
                prompt: "A [new issue] of your reading list came in. Save it for the weekend?",
                accent: .decision,
                isUrgent: false,
                question: .yesNo(yes: "[Saving it] for Saturday.", no: "[Archiving it].")
            ),
        ]
    }
}

/// Stands in for the real action while the UI is built.
struct SimulatedPerformer: ActionPerformer {
    func perform(_ summary: String, for notice: Notice) async {
        try? await Task.sleep(for: .seconds(1.6))
    }
}
