import Foundation

/// Tactile input always operates on one visible field.
enum Intent: Equatable {
    case step(Int), confirm, later, back
}

/// Only canonical app options cross the boundary from model to session.
extension CallSession {
    var actionContext: String {
        guard let notice = current, let draft else { return "Queue complete. No actions available." }
        let fields = notice.fields.map { $0.options.joined(separator: " | ") }.joined(separator: " then ")
        let selected = draft.values(notice).prefix(draft.field + 1).joined(separator: ", ")
        let extra: String
        switch notice.id {
        case .tone, .decision:
            extra = "Only quote this draft if explicitly asked: " + draft.detail(notice).spoken
        case .briefing:
            extra = "More detail moves up one level, less moves down one. Use update_selection and leave this item open."
        case .priority:
            extra = "This controls Studio chat alerts only during dinner. Mentions means only messages tagging the caller."
        default: extra = ""
        }
        return """
        Item: \(notice.id.rawValue). \(notice.prompt.spoken)
        \(extra)
        Valid fields in order: \(fields). Proposed so far: \(selected).
        \(draft.field == 0 && notice.fields.count > 1 ? "Only the day is proposed. Time still needed." : "Proposal complete.")
        """
    }

    func proposal(_ values: [String], finishing: Bool) -> Draft? {
        guard let notice = current, var result = draft, !values.isEmpty,
              values.count <= notice.fields.count else { return nil }
        // A locked day lets the caller supply just the period on the second turn.
        let timeOnly = notice.id == .schedule && result.field == 1 && values.count == 1 &&
            notice.fields[1].options.contains(values[0])
        guard !finishing || timeOnly || values.count == notice.fields.count else { return nil }
        for (offset, value) in values.enumerated() {
            let field = timeOnly ? 1 : offset
            guard let index = notice.fields[field].options.firstIndex(of: value) else { return nil }
            result.choices[field] = index
        }
        result.field = notice.fields.count - 1
        return result
    }
}
