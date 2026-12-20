import Foundation

@main enum SessionChecks {
    @MainActor static func main() {
        let suite = "psst-check-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let s = CallSession(defaults: defaults)
        func say(_ phrase: String) { s.hear(phrase, at: s.revision) }
        precondition(s.urgent && s.queue.count == 6)
        precondition(s.marks(inCall: false).count == 6)
        precondition(s.marks(inCall: true).suffix(3).map(\.shape) == [.circle, .diamond, .square])
        s.start()
        s.apply(.step(-1))
        precondition(s.boundary == 1)
        let start = s.revision
        say("send it")
        precondition(s.revision == start)
        s.apply(.step(1))
        s.apply(.confirm)
        precondition(s.draft?.field == 1 && s.acknowledgment == nil)
        s.apply(.step(1))
        s.hear("morning", at: start)
        precondition(s.draft?.choices == [1,2] && s.cue.contains("Wednesday evening"))
        s.pause()
        let restored = CallSession(defaults: defaults)
        restored.start()
        precondition(restored.draft == s.draft)
        s.start()
        s.apply(.back)
        precondition(s.draft?.field == 0)
        say("Wednesday evening")
        let version = s.revision
        s.apply(.confirm)
        precondition(s.revision == version + 1 && s.current?.id == .decision)
        precondition(s.progress.receipts.count == 1 && s.progress.receipts[0].contains("Wednesday evening"))
        precondition(s.liveCue(includeReceipt: true).contains("OK, sent.") && s.cue.contains("Advait"))
        precondition(!s.liveCue(includeReceipt: false).contains("sent"))
        s.hear("yes", at: version)
        precondition(s.current?.id == .decision)
        s.apply(.step(-1))
        precondition(s.acknowledgment == nil && s.cue.contains("reply no"))
        say("send it")
        precondition(s.current?.id == .snooze && s.progress.receipts.last!.contains("Sorry"))
        say("later")
        precondition(s.current?.id == .briefing && s.acknowledgment == nil)
        s.pause()
        s.start()
        precondition(s.current?.id == .briefing && s.progress.receipts.count == 2)
        s.reset()
        s.start()

        // Complete all six prompts without a single tap.
        say("Actually, Wednesday.")
        precondition(s.draft?.choices == [1,1])
        for text in ["Yes, actually wait", "don't send it", "yes but wait", "sounds good?", "maybe", "not yet", "yesterday"] {
            say(text)
            precondition(s.current?.id == .schedule && s.progress.receipts.isEmpty)
        }
        say("Yes, actually Thursday evening.")
        precondition(s.draft?.choices == [2,2] && s.progress.receipts.isEmpty)
        say("Yeah, sounds good.")
        precondition(s.progress.receipts.first?.contains("Thursday evening") == true)
        say("Yes.")
        precondition(s.current?.id == .snooze && s.progress.receipts.count == 2)
        say("fifteen minutes")
        say("send it")
        precondition(s.draft?.index == 2)
        say("That works for me.")
        precondition(s.acknowledgment == "Reminder set.")
        say("More details")
        precondition(s.draft?.index == 2)
        say("done")
        say("warmer")
        precondition(s.draft?.index == 2)
        say("Go ahead and send it.")
        precondition(s.current?.id == .priority && s.acknowledgment == "OK, sent.")
        say("everything")
        say("Perfect!")
        precondition(s.phase == .finished && s.progress.receipts.count == 6)
        precondition(s.liveCue(includeReceipt: true).contains("All set."))
        say("yes")
        precondition(s.progress.receipts.count == 6)
        s.reset(beginningWith: .decision)
        s.start()
        s.apply(.step(1))
        s.apply(.confirm)
        precondition(s.progress.parked == [.decision] && s.acknowledgment == nil)
        for _ in 0..<4 { s.apply(.confirm) }
        precondition(s.phase == .finished && s.marks(inCall: false).map(\.id) == ["decision"])
        s.pause()
        s.start()
        precondition(s.current?.id == .decision)
        // A natural turn can set a new value and complete it with one cue.
        s.reset()
        s.start()
        say("Yeah, let's do Wednesday evening")
        precondition(s.progress.receipts.first?.contains("Wednesday evening") == true)
        precondition(s.liveCue(includeReceipt: true).contains("Next,"))
        say("sure looks good")
        precondition(s.current?.id == .snooze && s.liveCue(includeReceipt: true).contains("Also,"))
        let before = s.revision
        for phrase in ["yeah lets do", "yeah lets do 12 min", "15 or 20 minutes",
                       "sure, wait", "maybe fifteen", "make it 15 minutes?", "yeah but 20"] {
            say(phrase)
            precondition(s.revision == before && s.turn(phrase, at: before)?.candidates.isEmpty == true)
        }
        say("yeah lets do 15 min")
        precondition(s.revision == before + 1 && s.current?.id == .briefing)
        precondition(s.progress.receipts.last == "Reminder in 15 min.")
        precondition(s.liveCue(includeReceipt: true).contains("15 minutes"))
        precondition(!s.liveCue(includeReceipt: false).contains("15 minutes"))
        say("what's next?")
        precondition(s.current?.id == .tone)
        say("Sure, make it warmer and send it.")
        precondition(s.progress.receipts.last?.contains("love to") == true)
        precondition(s.liveCue(includeReceipt: true).contains("Finally,"))
        say("just mentions please")
        precondition(s.phase == .finished && s.progress.receipts.last == "Mentions during dinner.")
        precondition(!s.liveCue(includeReceipt: true).contains("Finally,"))
        for phrase in ["yeah let's do 15min", "OK, make that fifteen minutes", "15 minutes works for me",
                       "Please remind me in fifteen", "sure, 15 minutes sounds great"] {
            s.reset(beginningWith: .snooze)
            s.start()
            say(phrase)
            precondition(s.progress.receipts == ["Reminder in 15 min."], "Failed: " + phrase)
        }
        s.reset(beginningWith: .decision)
        s.start()
        say("let's move on")
        precondition(s.progress.parked == [.decision] && s.progress.receipts.isEmpty)
        let freeform = s.turn("a quarter of an hour would suit me", at: s.revision)!
        precondition(freeform.interpreted("99") == nil && freeform.interpreted("2 or 3") == nil)
        if let answer = freeform.interpreted("2") { s.apply(answer) }
        precondition(s.progress.receipts == ["Reminder in 15 min."])
        print("PASS • conversational changes, casual approvals, handoffs, ambiguous choices and model bounds")
        print("PASS • instant checkmark, hands-free queue, mixed input, corrections, deferral, persistence and stale approvals")
    }
}
