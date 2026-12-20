import SwiftUI

extension Scenario {
    var screenColor: Color { Palette.color(for: accent) }
}

struct CallContent: View {
    let notice: Notice
    let draft: Draft
    let select: (Int) -> Void
    let editing: (Bool) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var options: [String] { draft.options(notice) }
    private var value: String { options[draft.index] }

    func message(last: Bool) -> AttributedString {
        let question: String
        switch notice.id {
        case .schedule:
            let when = draft.values(notice).prefix(draft.field + 1).joined(separator: " ")
            question = "Olenka can’t make it Tuesday afternoon. Do you want to reschedule it to [\(when)?]"
        case .decision:
            let answer = ["Say no?", "Say yes?", "Decide later?"][draft.index]
            question = "Advait wants to call at [7]. \(answer)"
        case .briefing:
            let summary = notice.details[draft.index]
            let headline = notice.details[0]
            if draft.index > 0, summary.hasPrefix(headline) {
                question = headline + " [" + summary.dropFirst(headline.count).trimmingCharacters(in: .whitespaces) + "]"
            } else {
                question = "[\(summary)]"
            }
        case .snooze:
            question = "Your ride arrives in 25 minutes. Remind you in [\(value)?]"
        case .tone, .priority:
            question = notice.prompt.spoken + " [\(notice.details[draft.index])]"
        }
        return Highlighted.attributed((last ? "Last one, " : "") + question, accent: notice.id.screenColor)
    }

    private var style: LiquidPicker.Style {
        switch notice.id {
        case .schedule where draft.field == 0: .weekdays
        case .decision: .binary
        case .priority: .levels
        case .briefing: .detail
        case .snooze: .minutes
        default: .text
        }
    }

    var body: some View {
        let selection = Binding(get: { draft.index }, set: select)
        let label = notice.fields.count > 1 ? (draft.field == 0 ? "Day" : "Time of day") : notice.id.rawValue.capitalized
        Group {
            if typeSize.isAccessibilitySize {
                Picker(label, selection: selection) { rows }
                    .pickerStyle(.menu).controlSize(.large)
            } else if notice.id == .tone {
                ToneArtwork(options: options, selection: selection, editing: editing)
            } else {
                LiquidPicker(items: options, selection: selection, style: style, onEditingChanged: editing)
                    .accessibilityLabel(label)
            }
        }
        .padding(.horizontal, 16)
        .id(draft.field)
    }

    @ViewBuilder private var rows: some View {
        ForEach(options.indices, id: \.self) { index in
            Text(options[index].lowercased()).tag(index)
        }
    }
}

/// Full ranges from the design, independent of the demo's shorter voice choices.
struct SliderStudy: View {
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0
    @State private var choices = [0, 4, 0]
    private let days = ["Monday", "Wednesday", "Thursday", "Friday"]
    private let summaries = [
        "",
        "It’s in the basement.",
        "It’s in the basement of d.school Studio 1 now.",
        "It’s in the basement of d.school Studio 1 now. Kris asked you to bring the paper prototype.",
        "It’s in the basement of d.school Studio 1 now. Kris asked you to bring the paper prototype from last Wednesday."
    ]
    private var style: LiquidPicker.Style { [.weekdays, .detail, .clock][page] }
    private var accent: Color { [Scenario.schedule, .briefing, .snooze][page].screenColor }
    private var items: [String] {
        switch page {
        case 0: days
        case 1: (1...5).map { "Level \($0)" }
        default: (1...12).map(String.init)
        }
    }

    private var message: String {
        switch page {
        case 0: return "Olenka can’t make it Tuesday afternoon. Do you want to reschedule it to [\(days[choices[0]])?]"
        case 1:
            let detail = summaries[choices[1]]
            return "Oh, and your design brief moved to 4PM." + (detail.isEmpty ? "" : " [\(detail)]")
        default: return "Last one, Advait moved your call back to [\(choices[2] + 1)PM]. Say yes?"
        }
    }

    var body: some View {
        PsstScreen(message: Highlighted.attributed(message, accent: accent),
                   remaining: Array([Scenario.schedule, .briefing, .snooze].dropFirst(page)), study: true, menuLabel: "Slider study") {
            Button("Done") { dismiss() }
        } art: {
            LiquidPicker(items: items, selection: $choices[page], style: style)
                .id(page)
                .accessibilityLabel(["Day", "Detail", "Hour"][page])
                .padding(.horizontal, 16)
                .onChange(of: choices) { SliderHaptics.shared.land() }
        } controls: {
            Picker("Slider", selection: $page) {
                Text("text").tag(0)
                Text("detail").tag(1)
                Text("number").tag(2)
            }.pickerStyle(.segmented).frame(maxWidth: 265)
            Button("Done") { dismiss() }.padding(.horizontal, 8).frame(height: 44).psstButton()
        }
        .preferredColorScheme(.dark)
    }
}

/// Direct, casual and warm use their own silhouettes, separate from queue marks.
private enum ToneForm: Int, CaseIterable {
    case spark, wave, bloom

    var anchor: CGPoint {
        switch self {
        case .spark: CGPoint(x: 108, y: 315)
        case .wave: CGPoint(x: 245, y: 222)
        case .bloom: CGPoint(x: 122, y: 91)
        }
    }

    func center(in size: CGSize, unit: CGFloat) -> CGPoint {
        CGPoint(x: size.width / 2 + (anchor.x - 180) * unit,
                y: size.height / 2 + (anchor.y - 202) * unit)
    }

    var angle: Double {
        switch self {
        case .spark: -17
        case .wave: -37
        case .bloom: 13
        }
    }

    func outline(in rect: CGRect, bend: CGFloat, pull: CGSize) -> Path {
        var path = Path()
        for i in 0..<192 {
            let a = CGFloat(i) * .pi / 96
            let x: CGFloat, y: CGFloat
            switch self {
            case .spark:
                let r = 0.45 + 0.55 * pow(0.5 + 0.5 * cos(4 * a), 3)
                x = r * cos(a)
                y = r * sin(a)
            case .wave:
                x = cos(a)
                y = 0.37 * sin(a) + 0.34 * sin(4 * x)
            case .bloom:
                let r = 0.84 + 0.16 * cos(7 * a)
                x = r * cos(a)
                y = r * sin(a)
            }
            let lens = 1 + bend * (1 - x * x - y * y)
            let weight = 0.5 + 0.5 * (x * pull.width + y * pull.height)
            let dx = x * lens + pull.width * weight + bend * 0.5 * x * y
            let dy = y * lens + pull.height * weight + bend * 0.4 * (x * x - 0.5)
            let point = CGPoint(x: rect.midX + dx * rect.width / 2, y: rect.midY + dy * rect.height / 2)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

private struct ToneArtwork: View {
    let options: [String]
    @Binding var selection: Int
    let editing: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @GestureState private var finger: CGPoint?
    @State private var tracking = false

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let unit = max(0.01, min(size.width / 360, size.height / 404))
            let focus = ToneForm.allCases[selection].center(in: size, unit: unit)
            ZStack {
                ForEach(ToneForm.allCases, id: \.rawValue) { form in
                    artwork(form, size: size, unit: unit, focus: focus)
                }
            }
            .frame(width: size.width, height: size.height)
            .animation(reduced ? nil : .spring(duration: 0.42, bounce: 0.28), value: selection)
            .animation(reduced ? nil : .interactiveSpring(response: 0.23, dampingFraction: 0.68), value: finger)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .updating($finger) { event, state, _ in state = event.location }
                .onChanged { event in
                    let p = event.location
                    func distance(_ i: Int) -> CGFloat {
                        let q = ToneForm.allCases[i].center(in: size, unit: unit)
                        return hypot(p.x - q.x, p.y - q.y)
                    }
                    guard let nearest = options.indices.min(by: { distance($0) < distance($1) }) else { return }
                    if !tracking {
                        tracking = true
                        editing(true)
                        if nearest == selection { SliderHaptics.shared.land() }
                    }
                    if nearest != selection && distance(nearest) + 6 < distance(selection) { selection = nearest }
                }
                .onEnded { _ in finish() })
            .onChange(of: finger == nil) { if finger == nil { finish() } }
            .onDisappear { finish() }
        }
        .frame(minHeight: 270)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reply tone")
        .accessibilityValue(options[selection])
        .accessibilityAdjustableAction { direction in
            let next = selection + (direction == .increment ? 1 : -1)
            if options.indices.contains(next) { selection = next }
        }
    }

    private func artwork(_ form: ToneForm, size: CGSize, unit: CGFloat, focus: CGPoint) -> some View {
        let center = form.center(in: size, unit: unit)
        let active = selection == form.rawValue
        let lens = reduced ? focus : (finger ?? focus)
        let delta = CGSize(width: lens.x - center.x, height: lens.y - center.y)
        let distance = hypot(delta.width, delta.height) / (unit * 100)
        let weight = reduced || finger == nil ? 0 : 1 - pow(tanh(distance), 2)
        let pull = CGSize(width: delta.width * weight / (unit * 140),
                          height: delta.height * weight / (unit * 140))
        let base: CGFloat = form == .wave ? 181 : 157
        let diameter = unit * base * (reduced ? 0.88 : (active ? 1 : 0.72) + weight * 0.11)
        let bleed = diameter * 1.65 + 32 * unit
        return Blob(outline: form.outline, expansion: 1, pull: pull)
            .frame(width: diameter, height: diameter)
            .rotationEffect(.degrees(form.angle + 30 * pull.width))
            .frame(width: bleed, height: bleed)
            .modifier(LensBlur(offset: delta, unit: reduced ? 0 : unit))
            .opacity(active ? 1 : 0.66)
            .position(center)
            .zIndex(active ? 1 : 0)
            .allowsHitTesting(false)
    }

    private func finish() {
        if tracking { tracking = false; editing(false) }
    }
}
