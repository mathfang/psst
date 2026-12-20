import SwiftUI

/// The column of +, − and ✓, with the queue beside the ✓.
struct CallControls: View {
    let session: CallSession

    var body: some View {
        let labels = ControlLabels(phase: session.phase)
        VStack(alignment: .trailing, spacing: 16) {
            RoundControl(systemImage: "plus", label: labels.increment) { session.increment() }
            RoundControl(systemImage: "minus", label: labels.decrement) { session.decrement() }
            HStack {
                QueueIndicator(items: session.queueItems, glyphSize: 22)
                Spacer()
                RoundControl(systemImage: "checkmark", label: labels.confirm, fill: confirmFill) { session.confirm() }
            }
        }
        .allowsHitTesting(!session.isBusy)
        .animation(.snappy, value: session.queueItems)
    }

    /// The accent invites the tap; grey while the answer is being carried out.
    private var confirmFill: Color {
        session.isBusy ? Palette.control : Palette.color(for: session.activeNotice?.accent)
    }
}

/// VoiceOver names for the three controls, by question type.
private struct ControlLabels {
    let increment: String
    let decrement: String
    let confirm: String

    init(phase: CallSession.Phase) {
        if case .asking(let notice, _) = phase, case .yesNo = notice.question {
            increment = "Later"
            decrement = "No"
            confirm = "Yes"
        } else {
            increment = "Next option"
            decrement = "Previous option"
            confirm = "Confirm"
        }
    }
}

struct RoundControl: View {
    let systemImage: String
    let label: String
    var fill: Color = Palette.control
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(Palette.ink)
                .frame(width: 84, height: 84)
                .background(fill, in: Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
        .animation(.smooth, value: fill)
    }
}
