import Foundation
import Observation

/// The call: works through the queue one notice at a time with +, − and ✓.
/// Pick questions: +/− step through options, ✓ locks one and moves to the next slot.
/// Yes/no questions: ✓ yes, − no, + later (to the back of the queue).
@MainActor @Observable
final class CallSession {
    enum Phase: Equatable {
        case idle
        case asking(Notice, Draft)
        case performing(Notice, summary: String)
    }

    struct Draft: Equatable {
        /// Options locked so far, one per slot.
        var picks: [Int] = []
        /// The option shown for the current slot.
        var cursor = 0
    }

    struct PickProgress: Equatable {
        let chosen: [String]
        let current: String
        var isUnderway: Bool { !chosen.isEmpty }
    }

    private(set) var queue: [Notice] = []
    private(set) var phase: Phase = .idle

    private let provider: any NoticeProvider
    private let performer: any ActionPerformer

    init(provider: any NoticeProvider, performer: any ActionPerformer) {
        self.provider = provider
        self.performer = performer
    }

    // MARK: Reading

    var activeNotice: Notice? {
        switch phase {
        case .idle: return nil
        case .asking(let notice, _), .performing(let notice, _): return notice
        }
    }

    var isBusy: Bool {
        if case .performing = phase { return true }
        return false
    }

    var pick: PickProgress? {
        guard case .asking(let notice, let draft) = phase,
              case .pick(let slots, _) = notice.question else { return nil }
        let chosen = zip(slots, draft.picks).map { options, index in options[index] }
        return PickProgress(chosen: chosen, current: slots[draft.picks.count][draft.cursor])
    }

    /// The queue as the call screen draws it: the active notice takes its accent.
    var queueItems: [QueueItem] {
        let activeID = activeNotice?.id
        return marks { $0.id == activeID ? $0.accent : nil }
    }

    /// The queue as the Live Activity draws it: urgent notices take their accent.
    var snapshot: PsstActivityAttributes.ContentState {
        .init(queue: marks { $0.isUrgent ? $0.accent : nil }, isUrgent: queue.contains(where: \.isUrgent))
    }

    // MARK: Intents

    func load() async {
        queue = await provider.pendingNotices()
    }

    func start() {
        guard case .idle = phase else { return }
        askNext()
    }

    func increment() {
        guard case .asking(let notice, var draft) = phase else { return }
        switch notice.question {
        case .pick(let slots, _):
            draft.cursor = (draft.cursor + 1) % slots[draft.picks.count].count
            phase = .asking(notice, draft)
        case .yesNo:
            later(notice)
        }
    }

    func decrement() {
        guard case .asking(let notice, var draft) = phase else { return }
        switch notice.question {
        case .pick(let slots, _):
            let count = slots[draft.picks.count].count
            draft.cursor = (draft.cursor - 1 + count) % count
            phase = .asking(notice, draft)
        case .yesNo(_, let no):
            perform(notice, summary: no)
        }
    }

    func confirm() {
        guard case .asking(let notice, var draft) = phase else { return }
        switch notice.question {
        case .pick(let slots, let confirmation):
            draft.picks.append(draft.cursor)
            draft.cursor = 0
            if draft.picks.count == slots.count {
                let words = zip(slots, draft.picks).map { options, index in options[index] }
                perform(notice, summary: Highlighted.fill(confirmation, with: words))
            } else {
                phase = .asking(notice, draft)
            }
        case .yesNo(let yes, _):
            perform(notice, summary: yes)
        }
    }

    // MARK: Flow

    private func askNext() {
        phase = queue.first.map { .asking($0, Draft()) } ?? .idle
    }

    private func later(_ notice: Notice) {
        guard queue.count > 1, let index = queue.firstIndex(of: notice) else { return }
        queue.append(queue.remove(at: index))
        askNext()
    }

    private func perform(_ notice: Notice, summary: String) {
        phase = .performing(notice, summary: summary)
        Task {
            await performer.perform(summary, for: notice)
            queue.removeAll { $0.id == notice.id }
            askNext()
        }
    }

    /// Marks in display order: the next notice sits at the right, as in the design.
    private func marks(accent: (Notice) -> NoticeAccent?) -> [QueueItem] {
        queue.reversed().enumerated().map { position, notice in
            QueueItem(id: notice.id, shape: .at(position), accent: accent(notice))
        }
    }
}
