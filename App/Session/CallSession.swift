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
    private(set) var acknowledgment: String?
    private var transition: String?
    private var transitions = 0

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

    private func ask(after receipt: String? = nil, deferred: Bool = false) {
        if let notice = current {
            if draft == nil { progress.draft = Draft(notice) }
            phase = .asking
        } else {
            phase = .finished
        }
        changed(receipt)
        if (receipt != nil || deferred) && !progress.pending.isEmpty {
            transition = progress.pending.count == 1 ? "Finally," : ["Next,", "Also,", "By the way,", "And"][transitions % 4]
            transitions += 1
        }
    }

    private func changed(_ receipt: String? = nil) {
        transition = nil
        acknowledgment = receipt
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
        progress.draft = next
        changed()
    }

    private func complete(_ answer: Draft, _ notice: Notice) {
        if notice.id == .decision && answer.index == 2 { park(); return }
        // Apply the whole spoken decision in one revision, without a preview cue.
        let changedChoice = answer != draft
        progress.receipts.append(answer.detail(notice).spoken)
        progress.pending.removeFirst()
        progress.draft = nil
        completion += 1
        let receipt = notice.id == .snooze && changedChoice
            ? "OK, \(answer.values(notice)[0].replacingOccurrences(of: " min", with: " minutes"))."
            : notice.acknowledgment
        ask(after: receipt)
    }

    private func park() {
        let id = progress.pending.removeFirst()
        progress.parked.append(id)
        progress.draft = nil
        ask(deferred: true)
    }

    var cue: String {
        guard let n = current, let d = draft else { return "End of queue. No more questions." }
        let options = d.options(n)
        let value = options[d.index]
        let detail = n.details.isEmpty ? "" : n.details[d.choices[0]]
        if n.id == .decision {
            return "Advait wants to call at 7. Ask whether to " +
                ["reply no.", "reply yes.", "decide later."][d.index]
        }
        if n.id == .schedule && d.field == 1 {
            return "Proposed reply to Olenka: \(d.detail(n).spoken). Ask if that works."
        }
        return "\(n.prompt.spoken) Current choice: \(value). \(detail) Options: \(options.joined(separator: ", "))."
    }

    func liveCue(includeReceipt: Bool) -> String {
        guard includeReceipt else { return cue }
        let opening = acknowledgment.map { "Completed in demo. Say “\($0)” once. " } ?? ""
        let bridge = transition.map { "Lead into the next topic with “\($0)” " } ?? ""
        return opening + bridge + cue
    }
}

#if os(iOS)
extension CallSession {
    var snapshot: PsstActivityAttributes.ContentState {
        .init(queue: marks(inCall: false), isUrgent: urgent)
    }
}
#endif
