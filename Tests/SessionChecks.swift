import Foundation

@main enum SessionChecks {
    @MainActor static func main() {
        let suite = "psst-check-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let s = CallSession(defaults: defaults)
        func voice(_ tool: VoiceTool, _ values: [String] = []) -> ActionResult {
            s.execute(VoiceAction(tool: tool, revision: s.revision, values: values))
        }
        precondition(s.urgent && s.queue.count == 6)
        precondition(s.marks(inCall: true).suffix(3).map(\.shape) == [.circle, .diamond, .square])
        precondition(voice(.confirm) == .unavailable)
        s.start()
        s.apply(.step(-1))
        precondition(s.boundary == 1)
        precondition(s.liveCue(opening: true).contains("How about Monday?"))
        let old = VoiceAction(tool: .confirm, revision: s.revision, values: [])
        s.apply(.step(1))
        precondition(s.liveCue().contains("Wednesday"))
        precondition(s.execute(old) == .stale)
        s.apply(.step(1))
        precondition(s.liveCue().contains("Thursday") && !s.liveCue().contains("back to"))
        s.apply(.step(-1))
        precondition(s.liveCue().contains("back to Wednesday"))
        precondition(s.liveCue(opening: true).contains("How about Wednesday?"))
        precondition(voice(.finish, ["Wednesday"]) == .invalid)
        precondition(voice(.confirm) == .updated)
        precondition(s.draft?.field == 1 && !s.sentReply)
        precondition(s.liveCue() == "Okay, Wednesday afternoon?")
        precondition(!s.liveCue(opening: true).hasPrefix("Okay,"))
        precondition(!s.liveCue().contains("back to"))
        s.apply(.step(1))
        precondition(s.affirmation == nil)
        precondition(s.draft?.choices == [1,2] && s.liveCue().contains("Wednesday evening"))
        s.pause()
        let restored = CallSession(defaults: defaults)
        restored.start()
        precondition(restored.draft == s.draft)
        s.start()
        precondition(voice(.back) == .updated)
        precondition(voice(.back) == .invalid)
        precondition(voice(.update, ["Thursday"]) == .updated)
        precondition(voice(.finish, ["morning"]) == .completed)
        precondition(s.progress.receipts.first?.contains("Thursday morning") == true)
        precondition(s.sentReply && s.liveCue().contains("Advait") && !s.liveCue().contains("sent"))
        precondition(!s.liveCue(opening: true).contains("sent"))
        s.apply(.step(-1))
        precondition(!s.sentReply && s.liveCue().contains("no to seven"))
        s.apply(.confirm)
        precondition(s.current?.id == .snooze && s.progress.receipts.last!.contains("Sorry"))
        precondition(voice(.postpone) == .deferred && !s.sentReply)
        precondition(s.current?.id == .briefing)
        s.pause()
        s.start()
        precondition(s.current?.id == .briefing && s.progress.receipts.count == 2)
        s.reset()
        s.start()
        precondition(voice(.finish, ["Wednesday","evening"]) == .completed)
        precondition(s.liveCue().hasPrefix("Perfect. Next,"))
        precondition(!s.liveCue(opening: true).contains("Perfect."))
        precondition(voice(.confirm) == .completed)
        precondition(s.liveCue().hasPrefix("Okay! Also,"))
        let version = s.revision
        precondition(voice(.finish, ["12 min"]) == .invalid)
        precondition(voice(.confirm, ["15 min"]) == .invalid)
        precondition(voice(.update, ["15 min","10 min"]) == .invalid)
        precondition(s.revision == version)
        precondition(voice(.finish, ["15 min"]) == .completed)
        precondition(s.revision == version + 1 && s.current?.id == .briefing)
        precondition(s.progress.receipts.last == "Reminder in 15 min.")
        precondition(!s.sentReply && s.liveCue().contains("Design crit"))
        precondition(voice(.update, ["Details"]) == .updated && s.draft?.index == 2)
        precondition(voice(.confirm) == .completed)
        precondition(voice(.finish, ["Warm"]) == .completed)
        precondition(s.progress.receipts.last?.contains("love to") == true)
        precondition(s.liveCue().contains("Finally,"))
        precondition(voice(.finish, ["Mentions"]) == .completed)
        precondition(s.phase == .finished && s.progress.receipts.count == 6)
        precondition(!s.liveCue().contains("Finally,"))
        s.reset(beginningWith: .decision)
        s.start()
        s.apply(.step(1))
        s.apply(.confirm)
        for _ in 0..<4 { s.apply(.confirm) }
        precondition(s.phase == .finished && s.marks(inCall: false).map(\.id) == ["decision"])
        s.pause()
        s.start()
        precondition(s.current?.id == .decision)
        func natural(_ line: String) -> Bool {
            !line.isEmpty && !["current response","selected:","context:","current topic","changed choice",
                               "options:","new topic","returning to earlier","optional bridge"].contains {
                line.lowercased().contains($0)
            }
        }
        for scenario in Scenario.allCases {
            s.reset(beginningWith: scenario)
            s.start()
            let opening = s.liveCue(opening: true)
            precondition(natural(opening))
            let current = s.draft!
            let notice = s.current!
            for i in notice.fields[0].options.indices where i != current.index {
                let choice = notice.fields[0].options[i]
                precondition(voice(.update, [choice]) == .updated)
                let reflection = s.liveCue()
                precondition(natural(reflection) && !s.sentReply)
            }
        }
        s.reset(beginningWith: .priority)
        s.start()
        s.apply(.step(1))
        precondition(s.liveCue() == "Oh, okay! Or everything?")
        s.reset(beginningWith: .tone)
        s.start()
        s.apply(.confirm)
        precondition(s.sentReply && s.liveCue().contains("Finally,"))
        s.apply(.confirm)
        precondition(!s.sentReply && s.liveCue() == "All set." && s.liveCue(opening: true).isEmpty)
        print("PASS • eyes-free context, revisited choices, reply-only chime, brief confirmations and final acknowledgment")
        print("PASS • independent tactile controls, five voice tools, atomic edits, persistence and stale approvals")
    }
}
