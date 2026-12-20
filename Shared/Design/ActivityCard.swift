import SwiftUI

/// The call cue: a round green button when something is urgent, a grey pill when calm.
struct CallControl: View {
    enum Style { case prominent, pill }

    let style: Style
    var diameter: CGFloat = 61

    var body: some View {
        switch style {
        case .prominent:
            Image(systemName: "phone.fill")
                .font(.system(size: diameter * 0.45, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: diameter, height: diameter)
                .background(Palette.green, in: Circle())
        case .pill:
            Label("Call", systemImage: "phone.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 10)
                .frame(height: 31)
                .background(Palette.control, in: Capsule())
        }
    }
}

/// The Live Activity face: queue at the left, call at the right.
/// The app's home screen reuses it, passing `onCall` to make the call cue a button.
struct ActivityCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let state: PsstActivityAttributes.ContentState
    var onCall: (@MainActor () -> Void)? = nil

    var body: some View {
        HStack {
            QueueOrEmpty(items: state.queue)
            Spacer(minLength: 12)
            call
        }
        .padding(.leading, 17)
        .padding(.trailing, 12)
        .frame(height: 85)
        .animation(reduced ? nil : .easeOut(duration: 0.18), value: state)
    }

    @ViewBuilder private var call: some View {
        let control = CallControl(style: state.isUrgent ? .prominent : .pill)
        if let onCall {
            Button(action: onCall) { control.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Call")
        } else {
            control
        }
    }
}

/// Shrinks a control a little while it is held.
struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
