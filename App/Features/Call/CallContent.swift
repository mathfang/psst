import SwiftUI

struct CallContent: View {
    let notice: Notice
    let draft: Draft
    let busy: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @ScaledMetric(relativeTo: .largeTitle) private var optionSize: CGFloat = 42
    private var accent: Color { Palette.color(for: notice.accent) }
    private var value: String { draft.options(notice)[draft.index] }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            if busy {
                prompt(notice.needsReview ? "Simulating…\n\(draft.detail(notice))" : draft.detail(notice))
            } else if draft.review != nil {
                prompt(draft.detail(notice))
                chip(value)
            } else {
                prompt(question).opacity(draft.field > 0 ? 0.65 : 1)
                options
            }
        }
        .padding(.top, draft.field > 0 && draft.review == nil ? 4 : 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduced ? nil : .easeOut(duration: 0.16), value: draft.field)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var question: String {
        guard notice.id == .decision else { return notice.prompt }
        return ["Advait wants to call at [7, say no?]", notice.prompt,
                "Advait wants to call at 7. [Decide later?]"][draft.index]
    }

    @ViewBuilder private var options: some View {
        switch notice.id {
        case .schedule:
            VStack(spacing: 10) {
                if draft.field > 0 { chip(draft.values(notice)[0], locked: true) }
                chip(value)
            }
        case .decision:
            EmptyView()
        case .snooze:
            chip(value)
            HStack(spacing: 0) {
                ForEach(0...draft.options(notice).count, id: \.self) { i in
                    if i > 0 {
                        Rectangle().fill(i <= draft.index+1 ? accent : Palette.control).frame(height: 4)
                    }
                    let active = i == draft.index+1
                    Circle().fill(active ? .white : (i <= draft.index ? accent : Color.gray))
                        .frame(width: active ? 17 : 7, height: active ? 17 : 7)
                }
            }.padding(.horizontal, 14).frame(height: 24).accessibilityHidden(true)
        case .briefing:
            Text(value).font(.headline).foregroundStyle(accent).padding(.horizontal, 8)
            Text(notice.details[draft.index]).font(.title2.weight(.medium)).padding(.horizontal, 8)
        case .tone:
            chip(value)
            Text("“\(notice.details[draft.index])”").font(.title2).padding(.horizontal, 8)
        case .priority:
            VStack(alignment: .leading, spacing: 8) {
                ForEach(draft.options(notice).indices, id: \.self) { i in
                    let active = draft.index == i
                    HStack {
                        Text(draft.options(notice)[i]).font(.title3.weight(.medium))
                        Spacer()
                        if active { Circle().fill(accent).frame(width: 10, height: 10) }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Palette.control, in: RoundedRectangle(cornerRadius: 18))
                    .opacity(active ? 1 : 0.55)
                    .accessibilityHidden(!active)
                }
            }.frame(maxWidth: 238)
            Text(notice.details[draft.index]).font(.body).padding(.horizontal, 8)
        }
    }

    private func prompt(_ text: String) -> some View {
        Text(Highlighted.attributed(text, accent: accent)).font(.title2.weight(.medium))
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 8)
    }

    private func chip(_ title: String, locked: Bool = false) -> some View {
        Text(title).font(.system(size: optionSize, weight: .medium))
            .minimumScaleFactor(0.65).lineLimit(2)
            .padding(.horizontal, 18).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background(locked ? accent : Palette.control, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityLabel(locked ? "Selected \(title)" : title)
    }
}
