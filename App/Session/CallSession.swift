import Combine
import Foundation

@MainActor final class CallSession: ObservableObject {
    enum Phase { case idle, asking, finished }
    struct Progress: Codable {
        var pending: [Scenario]
        var parked: [Scenario] = []
        var draft: Draft?
        var receipts: [String] = []
    }

    private let catalog: [Notice]
    private let defaults: UserDefaults
    private let storage = "psst.demo.progress.v1"
    private(set) var sentReply = false
    private(set) var affirmation: String?
    private var transition: String?
    private var transitions = 0
    private var previousLevel: Int?
    private var lastWasDeferred = false
    private var visited = Set<[Int]>()
    private var revisiting = false

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var progress: Progress
    @Published private(set) var revision = 0
    @Published private(set) var selection = 0
    @Published private(set) var confirmation = 0
    @Published private(set) var boundary = 0
    @Published private(set) var completion = 0

    init(provider: NoticeProvider = SampleNoticeProvider(), defaults: UserDefaults = .standard) {
        let items = provider.notices
        catalog = items
        self.defaults = defaults
        var restored = Progress(pending: items.map(\.id))
        if let data = defaults.data(forKey: storage),
           let saved = try? JSONDecoder().decode(Progress.self, from: data),
           Set(saved.pending + saved.parked).isSubset(of: Set(items.map(\.id))) {
            restored = saved
            if let first = items.first(where: { $0.id == saved.pending.first }),
               saved.draft?.valid(for: first) != true { restored.draft = nil }
        }
        progress = restored
    }

    var queue: [Notice] {
        progress.pending.compactMap { id in catalog.first { $0.id == id } }
    }
    var current: Notice? { queue.first }
    var draft: Draft? { progress.draft }
    var canBack: Bool { (draft?.field ?? 0) > 0 }
    var urgent: Bool { queue.contains(where: \.urgent) }

    func marks(inCall: Bool) -> [QueueItem] {
        // Keep the full count for accessibility, even when only three marks fit.
        let deferred = !inCall && progress.pending.isEmpty
        let ids = deferred ? progress.parked : progress.pending
        let firstVisible = max(0, ids.count - 3)
        return ids.reversed().enumerated().compactMap { offset, id in
            guard let notice = catalog.first(where: { $0.id == id }) else { return nil }
            let highlight = !deferred && (inCall ? id == ids.first : notice.urgent)
            return QueueItem(id: id.rawValue, shape: .at(max(0, offset - firstVisible)),
                             accent: highlight ? notice.accent : nil)
        }
    }

    func start() {
        guard phase == .idle else { return }
        if queue.isEmpty && !progress.parked.isEmpty {
            progress.pending = progress.parked
            progress.parked = []
        }
        ask()
    }

    func pause() {
        phase = .idle
        changed()
    }

    func reset(beginningWith first: Scenario? = nil) {
        pause()
        var ids = catalog.map(\.id)
        if let first, let i = ids.firstIndex(of: first) {
            ids = Array(ids[i...])
        }
        transitions = 0
        progress = Progress(pending: ids)
        changed()
    }

    private func ask(advanced: Bool = false, sent: Bool = false, affirmation: String? = nil) {
        if let notice = current {
            if draft == nil { progress.draft = Draft(notice) }
            phase = .asking
        } else {
            phase = .finished
        }
        lastWasDeferred = false
        previousLevel = nil
        visited.removeAll()
        changed(sent: sent, affirmation: affirmation)
        if advanced && !progress.pending.isEmpty {
            transition = progress.pending.count == 1 ? "Finally," : ["Next,", "Also,", "By the way,", "And"][transitions % 4]
            transitions += 1
        }
    }

    private func changed(sent: Bool = false, affirmation: String? = nil) {
        self.affirmation = affirmation
        transition = nil
        sentReply = sent
        revisiting = false
        if phase == .asking, let draft {
            // A day and a complete day/time are distinct proposals.
            revisiting = !visited.insert(Array(draft.choices.prefix(draft.field + 1))).inserted
        }
        revision += 1
        defaults.set(try? JSONEncoder().encode(progress), forKey: storage)
    }

    /// One accepted voice action changes the revision exactly once.
    func execute(_ action: VoiceAction) -> ActionResult {
        guard revision == action.revision else { return .stale }
        guard phase == .asking, let notice = current, let draft else { return .unavailable }
        guard action.tool.needsValues == !action.values.isEmpty else { return .invalid }
        switch action.tool {
        case .update, .finish:
            let finish = action.tool == .finish
            guard let proposed = proposal(action.values, finishing: finish) else { return .invalid }
            if finish {
                guard !(notice.id == .decision && proposed.index == 2) else { return .invalid }
                complete(proposed, notice)
                return .completed
            }
            guard proposed != draft else { return .updated }
            previousLevel = notice.id == .briefing ? draft.index : nil
            progress.draft = proposed
            selection += 1
            changed()
            return .updated
        case .confirm:
            let deferred = notice.id == .decision && draft.index == 2
            let needsTime = draft.field + 1 < notice.fields.count
            apply(.confirm)
            return deferred ? .deferred : needsTime ? .updated : .completed
        case .postpone:
            park()
            return .deferred
        case .back:
            guard canBack else { return .invalid }
            apply(.back)
            return .updated
        }
    }

    func apply(_ intent: Intent) {
        guard phase == .asking, let notice = current, var next = draft else { return }
        switch intent {
        case .step(let delta):
            let index = next.index + delta
            guard next.options(notice).indices.contains(index) else { boundary += 1; return }
            next.select(index)
        case .back:
            guard canBack else { boundary += 1; return }
            next.field -= 1
        case .later:
            park()
            return
        case .confirm:
            switch next.confirm(notice) {
            case .changed: confirmation += 1
            case .deferItem: park(); return
            case .finish: complete(next, notice); return
            }
        }
        if intent != .confirm { selection += 1 }
        previousLevel = notice.id == .briefing ? draft?.index : nil
        progress.draft = next
        changed(affirmation: intent == .confirm ? "Okay," : nil)
    }

    private func complete(_ answer: Draft, _ notice: Notice) {
        if notice.id == .decision && answer.index == 2 { park(); return }
        // Apply the whole spoken decision in one revision, without a preview cue.
        progress.receipts.append(answer.detail(notice).spoken)
        progress.pending.removeFirst()
        progress.draft = nil
        completion += 1
        // Keep the reaction with the next topic, in the same audio turn.
        let reaction: String
        switch notice.id {
        case .schedule: reaction = "Perfect."
        case .decision: reaction = answer.index == 0 ? "Got it." : "Okay!"
        case .snooze: reaction = "You got it."
        case .briefing: reaction = "Mm-hm."
        case .tone: reaction = "Perfect."
        case .priority:
            reaction = ["Okay, Studio chat stays quiet during dinner.",
                        "Okay, only Studio chat mentions during dinner.",
                        "Okay, all Studio chat alerts stay on during dinner."][answer.index]
        }
        ask(advanced: true, sent: notice.isReply, affirmation: reaction)
    }

    private func park() {
        let id = progress.pending.removeFirst()
        progress.parked.append(id)
        progress.draft = nil
        ask(advanced: true, affirmation: "Okay, later.")
        lastWasDeferred = true
    }

    /// Keep app metadata out of the spoken channel. Every cue should sound
    /// conversational even if Live uses it word for word.
    func liveCue(opening: Bool = false) -> String {
        let response = opening ? nil : affirmation
        guard let n = current, let d = draft else {
            guard phase == .finished, let response else { return "" }
            let saved = progress.parked.count
            let closing = saved == 0 ? "That’s everything for now. Talk soon!" :
                "I’ve saved \(saved == 1 ? "one thing" : "\(saved) things") for later. That’s it for now. Talk soon!"
            return lastWasDeferred ? closing : response + " " + closing
        }
        let values = d.values(n)
        let introducing = opening || transition != nil
        let lead = [response, opening ? nil : transition].compactMap { $0 }.map { $0 + " " }.joined()
        func vary(_ choices: [String]) -> String { choices[selection % choices.count] }
        func alternative(_ value: String) -> String {
            if revisiting {
                return vary(["Mm, back to \(value).", "Oh, \(value) again?", "Okay, back to \(value)."])
            }
            return vary(["Oh, okay! So \(value)?", "Or \(value)?", "Hmm… \(value)?", "Oh, \(value)!"])
        }
        switch n.id {
        case .schedule:
            let when = values.prefix(d.field + 1).joined(separator: " ")
            if introducing { return lead + "Olenka can't do Tuesday afternoon. How about \(when)?" }
            if let response { return "\(response) \(when)?" }
            return alternative(when)
        case .decision:
            if introducing {
                return lead + "Advait wants to call at seven. " + [
                    "Want me to text him that you can’t make it?",
                    "Should I text him back and let him know that works for you?",
                    "Should we leave his text for later?"
                ][d.index]
            }
            return [
                "Want me to text Advait that you can’t make it at seven?",
                "Should I text Advait back and say seven works for you?",
                "We could leave Advait’s text unanswered and come back to it later."
            ][d.index]
        case .snooze:
            let delay = values[0].replacingOccurrences(of: " min", with: " minutes")
            if introducing {
                return lead + (lead.isEmpty ? "Your" : "your") + " ride's here in 25 minutes. Want a nudge in \(delay)?"
            }
            return alternative(delay)
        case .briefing:
            let detail = CritBriefing.spoken(level: d.index, from: introducing ? nil : previousLevel)
            return lead + detail
        case .tone:
            if introducing {
                let style = ["short, direct", "casual", "warm, enthusiastic"][d.index]
                return lead + "Maya’s asking if you can review her portfolio tonight. Want me to send her a \(style) yes?"
            }
            return [
                "We could keep it short and just tell Maya you’ll take a look tonight.",
                "Or keep it casual and let Maya know you’ll take a look tonight.",
                "How about a warmer text, so Maya knows you’d love to look it over tonight?"
            ][d.index]
        case .priority:
            if introducing {
                let plan = [
                    "Want me to silence all its alerts until dinner’s over?",
                    "Should I keep it quiet during dinner unless someone mentions you?",
                    "Want me to let every message alert you during dinner?"
                ][d.index]
                return lead + "Studio chat’s been busy. " + plan
            }
            return [
                "Or I can keep all of Studio chat quiet through dinner, even mentions.",
                "Okay, just the mentions. Everything else in Studio chat can wait until after dinner.",
                "Oh, okay! Or I can let every Studio chat message through, even during dinner."
            ][d.index]
        }
    }

    func voicePrompt(opening: Bool = false) -> VoicePrompt {
        VoicePrompt(line: liveCue(opening: opening), revision: revision, context: actionContext)
    }
}

#if os(iOS)
extension CallSession {
    var snapshot: PsstActivityAttributes.ContentState {
        .init(queue: marks(inCall: false), isUrgent: urgent)
    }
}
#endif
