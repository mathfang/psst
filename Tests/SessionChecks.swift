import Foundation

@main enum SessionChecks {
    @MainActor static func main() async throws {
        let suite = "psst-check-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let s = CallSession(defaults: defaults)
        precondition(s.urgent && s.queue.count == 6)
        precondition(s.marks(inCall: false).count == 6)
        precondition(s.marks(inCall: true).suffix(3).map(\.shape) == [.circle, .diamond, .square])
        s.start()
        let start = s.revision
        s.apply(.step(-1))
        precondition(s.boundary == 1)
        s.hear("Actually, Wednesday.", at: start)
        precondition(s.draft?.choices == [1,1] && s.draft?.field == 1)
        s.apply(.step(1))
        s.hear("morning", at: start)
        precondition(s.draft?.choices == [1,2])
        s.apply(.confirm)
        precondition(s.cue.contains("Wednesday evening"))
        s.pause()
        let restored = CallSession(defaults: defaults)
        restored.start()
        precondition(restored.draft == s.draft)
        s.start()
        s.apply(.step(-1))
        s.apply(.confirm)
        precondition(s.draft?.field == 0 && s.draft?.review == nil)
        s.hear("Wednesday evening", at: s.revision)
        s.apply(.confirm)
        s.hear("send it", at: s.revision)
        s.apply(.confirm)
        precondition(s.isBusy)
        try await Task.sleep(for: .milliseconds(1100))
        precondition(s.current?.id == .decision && !s.urgent && s.progress.receipts.count == 1)
        s.apply(.step(-1))
        precondition(s.draft?.index == 0 && !s.isBusy)
        s.apply(.confirm)
        precondition(s.cue.contains("Sorry"))
        s.apply(.back)
        s.hear("later", at: s.revision)
        precondition(s.current?.id == .snooze)
        for (text, id) in [("fifteen minutes",Scenario.snooze), ("more details",.briefing), ("warmer",.tone), ("everything",.priority)] {
            precondition(s.current?.id == id)
            s.hear(text, at: s.revision)
            precondition(s.draft?.index == 2)
            s.apply(.confirm)
            if id == .tone {
                precondition(s.draft?.review == 1)
                s.apply(.confirm)
            }
            try await Task.sleep(for: .milliseconds(1100))
        }
        precondition(s.phase == .finished && s.progress.receipts.count == 5)
        precondition(s.marks(inCall: false).map(\.id) == ["decision"])
        precondition(!s.urgent)
        s.pause()
        s.start()
        precondition(s.current?.id == .decision)
        s.apply(.confirm)
        s.apply(.confirm)
        s.pause()
        try await Task.sleep(for: .milliseconds(1050))
        precondition(s.queue.count == 1 && s.progress.receipts.count == 5)
        print("PASS • six scenarios, voice/touch handoff, review, persistence, deferral, stale input and cancelled completion")
    }
}
