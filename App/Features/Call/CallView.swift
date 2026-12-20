import SwiftUI

/// The call screen: the question and its options at the top, the controls and queue at the bottom.
struct CallView: View {
    let session: CallSession

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CallContent(session: session)
            Spacer(minLength: 24)
            CallControls(session: session)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.surface, in: .rect(cornerRadius: 48, style: .continuous))
        .padding(10)
        .sensoryFeedback(.selection, trigger: session.phase)
    }
}

/// The words of the moment: the question, then the line shown while it is carried out.
private struct CallContent: View {
    let session: CallSession

    var body: some View {
        switch session.phase {
        case .idle:
            EmptyView()
        case .asking(let notice, _):
            VStack(alignment: .leading, spacing: 20) {
                PromptView(text: notice.prompt, accent: notice.accent, isDimmed: session.pick?.isUnderway ?? false)
                if let pick = session.pick {
                    OptionStack(pick: pick, accent: notice.accent)
                }
            }
        case .performing(let notice, let summary):
            PromptView(text: summary, accent: notice.accent)
                .padding(.top, 52)
        }
    }
}

struct PromptView: View {
    let text: String
    let accent: NoticeAccent
    var isDimmed = false

    var body: some View {
        Text(Highlighted.attributed(text, accent: Palette.color(for: accent)))
            .font(.system(size: 22, weight: .medium))
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .opacity(isDimmed ? 0.4 : 1)
            .animation(.smooth, value: isDimmed)
    }
}

/// Locked picks in the accent, the option under consideration in grey.
struct OptionStack: View {
    let pick: CallSession.PickProgress
    let accent: NoticeAccent

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(pick.chosen.enumerated()), id: \.offset) { _, title in
                OptionChip(title: title, fill: Palette.color(for: accent))
            }
            OptionChip(title: pick.current, fill: Palette.control)
        }
        .animation(.snappy, value: pick)
    }
}

struct OptionChip: View {
    let title: String
    let fill: Color

    var body: some View {
        Text(title)
            .font(.system(size: 44, weight: .medium))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.interpolate)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(fill, in: .rect(cornerRadius: 22, style: .continuous))
    }
}
