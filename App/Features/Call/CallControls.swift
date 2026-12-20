import SwiftUI

struct CallControls: View {
    @ObservedObject var session: CallSession
    let notice: Notice
    let draft: Draft
    let diameter: CGFloat

    var body: some View {
        VStack(alignment: .trailing, spacing: 12) {
            step(1)
            step(-1)
            HStack {
                QueueIndicator(items: session.marks(inCall: true), glyphSize: 22)
                Spacer(minLength: 6)
                RoundControl(systemImage: "checkmark", label: confirmLabel, diameter: diameter,
                             fill: session.isBusy ? Palette.control : Palette.color(for: notice.accent)) {
                    session.apply(.confirm)
                }
                .accessibilityHint(draft.review == nil && notice.needsReview ? "Review before sending" : "")
            }
        }.disabled(session.isBusy)
    }

    private var confirmLabel: String {
        let value = draft.options(notice)[draft.index]
        if draft.review != nil { return value == "Send" ? "Simulate send" : value }
        if notice.id == .briefing { return "Finish briefing" }
        return "Confirm \(value)"
    }

    private func step(_ delta: Int) -> some View {
        let index = draft.index + delta
        let options = draft.options(notice)
        let label = delta > 0 ? "Next" : "Previous"
        return RoundControl(systemImage: delta > 0 ? "plus" : "minus",
                            label: options.indices.contains(index) ? "\(label), \(options[index])" : "\(label), limit reached",
                            diameter: diameter) { session.apply(.step(delta)) }
    }
}

struct RoundControl: View {
    let systemImage: String
    let label: String
    let diameter: CGFloat
    var fill: Color = Palette.control
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: diameter * 0.39, weight: .medium))
                .foregroundStyle(Palette.ink)
                .frame(width: diameter, height: diameter)
                .background(fill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }
}
