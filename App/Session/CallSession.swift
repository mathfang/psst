import Combine
import Foundation

@MainActor final class CallSession: ObservableObject {
    enum Phase { case idle, asking, performing, finished }
    struct Progress: Codable {
        var pending: [Scenario]
        var parked: [Scenario] = []
        var draft: Draft?
        var receipts: [String] = []
    }

    private let catalog: [Notice]
    private let defaults: UserDefaults
    private let storage = "psst.demo.progress.v1"
    private let performer = SimulatedPerformer()
    private var pendingTask: Task<Void, Never>?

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
    var isBusy: Bool { phase == .performing }
    var canBack: Bool { draft?.review != nil || (draft?.field ?? 0) > 0 }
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
        pendingTask?.cancel()
        pendingTask = nil
        phase = .idle
        changed()
    }

    func reset(beginningWith first: Scenario? = nil) {
        pause()
        var ids = catalog.map(\.id)
        if let first, let i = ids.firstIndex(of: first) {
            ids = Array(ids[i...])
        }
        progress = Progress(pending: ids)
        changed()
    }

    private func ask() {
        if let notice = current {
            if draft == nil { progress.draft = Draft(notice) }
            phase = .asking
        } else {
            phase = .finished
        }
        changed()
    }

    private func changed() {
        revision += 1
        defaults.set(try? JSONEncoder().encode(progress), forKey: storage)
    }

    func hear(_ phrase: String, at version: Int) {
        guard revision == version, let notice = current, let draft,
              let intent = SpokenChoice.parse(phrase, notice: notice, draft: draft) else { return }
        apply(intent)
    }

    func apply(_ intent: Intent) {
        guard phase == .asking, let notice = current, var next = draft else { return }
        switch intent {
        case .step(let delta):
            let index = next.index + delta
            guard next.options(notice).indices.contains(index) else { boundary += 1; return }
            next.select(index)
        case .schedule(let day, let period):
            guard notice.id == .schedule else { return }
            next.review = nil
            if let day { next.choices[0] = day }
            if let period { next.choices[1] = period }
            next.field = 1
        case .select(let field, let index):
            next.review = nil
            next.field = field
            next.select(index)
        case .back:
            guard canBack else { boundary += 1; return }
            if next.review != nil { next.review = nil } else { next.field -= 1 }
        case .later:
            park()
            return
        case .confirm:
            confirmation += 1
            switch next.confirm(notice) {
            case .changed: break
            case .deferItem: park(); return
            case .finish:
                phase = .performing
                changed()
                let summary = next.detail(notice).spoken
                pendingTask = Task { [weak self, performer] in
                    do { try await performer.perform() } catch { return }
                    guard let self, !Task.isCancelled else { return }
                    self.progress.receipts.append(summary)
                    self.progress.pending.removeFirst()
                    self.progress.draft = nil
                    self.completion += 1
                    self.ask()
                }
                return
            }
        }
        if intent != .confirm { selection += 1 }
        progress.draft = next
        changed()
    }

    private func park() {
        let id = progress.pending.removeFirst()
        progress.parked.append(id)
        progress.draft = nil
        ask()
    }

    var cue: String {
        guard let n = current, let d = draft else { return "All done." }
        if isBusy { return "Demo complete. Nothing sent." }
        let options = d.options(n)
        let detail = n.details.isEmpty ? "" : n.details[d.choices[0]]
        let context = d.review != nil ? d.detail(n) : n.prompt
        let locked = d.review == nil ? d.values(n).prefix(d.field).joined(separator: " ") : ""
        return "\(context.spoken) \(locked) \(options[d.index]). \(d.review == nil ? detail : "") Options: \(options.joined(separator: ", "))."
    }
}

#if os(iOS)
extension CallSession {
    var snapshot: PsstActivityAttributes.ContentState {
        .init(queue: marks(inCall: false), isUrgent: urgent)
    }
}
#endif
