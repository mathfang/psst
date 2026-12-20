import SwiftUI

private extension EnvironmentValues {
    @Entry var callContentScale: CGFloat = 1
}

struct PsstMenuBar<Actions: View>: View {
    let label: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        Menu(content: actions) {
            Image(systemName: "ellipsis").font(.body.bold())
                .frame(width: 44, height: 44)
        }
        .psstButton()
        .tint(.white)
        .accessibilityLabel(label)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

/// The message stays aligned across home, empty and in-call states.
/// Only the message and artwork scroll when larger type needs more space.
struct PsstScreen<Actions: View, Art: View, Controls: View>: View {
    @Environment(\.callContentScale) private var contentScale
    let message: AttributedString
    @Environment(\.accessibilityReduceMotion) private var reduced
    var remaining: [Scenario] = []
    var study = false
    let menuLabel: String
    @ViewBuilder let actions: () -> Actions
    @ViewBuilder let art: () -> Art
    @ViewBuilder let controls: () -> Controls

    var body: some View {
        GeometryReader { screen in
            VStack(spacing: 0) {
                PsstMenuBar(label: menuLabel, actions: actions)

                ViewThatFits(in: .vertical) {
                    mainContent
                    ScrollView { mainContent }.scrollBounceBehavior(.basedOnSize)
                }

                HStack(spacing: 12) { controls() }
                    .padding(.bottom, max(0, 32 - screen.safeAreaInsets.bottom))
            }
            // Keep safe-area measurements fixed and transform the picker and glass controls together.
            .geometryGroup()
            .scaleEffect(contentScale)
        }
        .foregroundStyle(.white)
        .tint(.white)
        .background(Color(hex: 0x212121).ignoresSafeArea())
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 17) {
                Group {
                    if study {
                        HStack(spacing: 8) {
                            ForEach(remaining) { scenario in
                                ShapeGlyph(shape: scenario.shape, color: scenario.screenColor)
                                    .opacity(scenario == remaining.first ? 1 : 0.48)
                                    .transition(.queueMark)
                            }
                        }
                        .animation(reduced ? nil : .easeInOut(duration: 0.28), value: remaining)
                    } else {
                        Color.clear
                            .frame(width: max(0, CGFloat(remaining.count) * 22 - 8))
                            .anchorPreference(key: QueueBounds.self, value: .bounds) {
                                remaining.isEmpty ? [:] : [.asking: $0]
                            }
                    }
                }
                .frame(height: 14)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(remaining.count) remaining")
                .accessibilityHidden(remaining.isEmpty)
                Text(message)
                    .font(.title2.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 19).padding(.trailing, 17)
            .padding(.top, 23)

            art()
                .frame(maxWidth: 402, maxHeight: .infinity)
        }
    }
}

extension View {
    @ViewBuilder func psstButton(prominent: Bool = false) -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.plain)
                .glassEffect(.regular.tint(prominent ? .green : nil).interactive(), in: .capsule)
        } else {
            buttonStyle(.plain)
                .background(prominent ? Color.green : Palette.surface, in: Capsule())
        }
    }
}

struct CallControls: View {
    @ObservedObject var session: CallSession
    let notice: Notice
    let draft: Draft

    var body: some View {
        Section("Demo · Nothing will be sent") {
            Button(confirmLabel, systemImage: "checkmark") { session.apply(.confirm) }
            Button("Next", systemImage: "plus") { session.apply(.step(1)) }
            Button("Previous", systemImage: "minus") { session.apply(.step(-1)) }
        }
    }

    private var confirmLabel: String {
        let value = draft.options(notice)[draft.index]
        if notice.id == .decision && draft.index == 2 { return "Save for later" }
        if notice.isReply && draft.field == notice.fields.count - 1 {
            return "Simulate sending " + draft.detail(notice).spoken
        }
        if notice.id == .briefing { return "Finish briefing" }
        return "Confirm \(value)"
    }
}

/// Each strip owns only the outer margin, leaving picker gestures in the center.
struct CallEdgeActions: ViewModifier {
    @ObservedObject var session: CallSession
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var leftSpread: CGFloat = 0
    @State private var rightSpread: CGFloat = 0

    func body(content: Content) -> some View {
        let pull = max(leftSpread, rightSpread)
        content
            .environment(\.callContentScale, reduced ? 1 : 1 - 0.028 * pull)
            .overlay { edges }
    }

    private var edges: some View {
        GeometryReader { screen in
            // Read the safe area before expanding the gesture strips to the glass.
            let radius: CGFloat = screen.safeAreaInsets.bottom == 0 ? 0 :
                (screen.safeAreaInsets.top >= 54 ? 54 : 40)
            ZStack {
                edge(confirm: false, radius: radius)
                edge(confirm: true, radius: radius)
            }
            .ignoresSafeArea()
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func edge(confirm: Bool, radius: CGFloat) -> some View {
        EdgeSwipe(confirm: confirm, radius: radius, revision: session.revision,
                  spread: confirm ? $rightSpread : $leftSpread) {
            let confirmation = session.confirmation
            let completion = session.completion
            session.apply(confirm ? .confirm : .later)
            // CallView already supplies both confirmation and completion feedback.
            if session.confirmation == confirmation && session.completion == completion {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
        }
    }
}

private struct EdgeSwipe: View {
    let confirm: Bool
    let radius: CGFloat
    let revision: Int
    @Binding var spread: CGFloat
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @GestureState private var tracking = false
    @State private var depth: CGFloat = 0
    @State private var center: CGFloat = 0
    @State private var armed = false
    @State private var ticked = false
    private let threshold: CGFloat = 60

    private func distance(_ value: DragGesture.Value) -> CGFloat {
        let travel = value.translation.width * (confirm ? -1 : 1)
        return travel > abs(value.translation.height) ? travel : 0
    }

    var body: some View {
        GeometryReader { proxy in
            Color.clear
                .frame(width: 16)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 8)
                    .updating($tracking) { _, state, _ in state = true }
                    .onChanged { update($0, height: proxy.size.height) }
                    .onEnded { value in
                        let commit = distance(value) >= threshold
                        retract(committed: commit)
                        if commit { action() }
                    })
                // Invalidate stale touches without tearing down the returning bubble.
                .id(revision)
                .frame(maxWidth: .infinity, alignment: confirm ? .trailing : .leading)

            BezelBubble(confirm: confirm, depth: depth, spread: spread, center: center,
                        armed: armed, reduced: reduced, radius: radius)
                .allowsHitTesting(false)
        }
        .onChange(of: tracking) { if !tracking && depth > 0 { retract(committed: false) } }
        .onChange(of: revision) { if depth > 0 { retract(committed: false) } }
        .sensoryFeedback(confirm ? .impact(flexibility: .rigid, intensity: 0.55) : .selection,
                         trigger: ticked) { _, ready in ready }
    }

    private func update(_ value: DragGesture.Value, height: CGFloat) {
        let pull = distance(value)
        let excess = max(0, pull - threshold)
        let y = value.startLocation.y + (reduced ? 0 : value.translation.height * 0.35)
        let target = min(height - 150, max(150, y))
        if depth == 0 { center = target }
        withAnimation(reduced ? nil : .interactiveSpring(response: 0.13, dampingFraction: 0.86)) {
            center = target
            depth = min(pull, threshold) + (reduced ? 0 : 18 * excess / (excess + 40))
            armed = pull >= threshold
        }
        // The shoulders trail the fingertip, then relax outward when held.
        withAnimation(reduced ? nil : .interactiveSpring(response: 0.24, dampingFraction: 0.78)) {
            spread = min(1, pull / threshold)
        }
        // Keep the release test exact, but don't buzz repeatedly near the detent.
        if armed { ticked = true }
        else if pull < threshold - 8 { ticked = false }
    }

    private func retract(committed: Bool) {
        ticked = false
        withAnimation(reduced ? nil : .spring(duration: committed ? 0.32 : 0.23, bounce: 0.12)) {
            depth = 0
            spread = 0
            armed = false
        }
    }
}

private struct BezelBubble: View {
    let confirm: Bool
    let depth: CGFloat
    let spread: CGFloat
    let center: CGFloat
    let armed: Bool
    let reduced: Bool
    let radius: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let progress = min(1, depth / 60)
            let inset = reduced ? 0 : 4 * spread
            let x = inset + depth * 0.5
            if #available(iOS 26, *) {
                ConcentricRectangle(corners: .concentric(minimum: .fixed(radius)))
                    .stroke(.black, lineWidth: 2 * inset)
            } else {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(.black, lineWidth: 2 * inset)
            }
            BezelProfile(depth: depth, inset: inset)
                .fill(.black)
                .frame(height: 220)
                .scaleEffect(x: confirm ? -1 : 1, y: 1)
                .position(x: proxy.size.width / 2, y: center)

            Image(systemName: confirm ? "checkmark" : "clock")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white)
                .scaleEffect(reduced ? 1 : armed ? 1 : 0.68 + 0.15 * progress)
                .opacity(armed ? 1 : max(0, progress - 0.35))
                .position(x: confirm ? proxy.size.width - x : x, y: center)
        }
    }
}

private struct BezelProfile: Shape {
    var depth: CGFloat
    var inset: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(depth, inset) }
        set { depth = newValue.first; inset = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        guard depth > 0 else { return Path() }
        let d = depth
        let h = 50 + 0.45 * d + 5.5 * max(0, inset)
        let y = rect.midY
        var path = Path()
        path.move(to: CGPoint(x: 0, y: y - h))
        path.addLine(to: CGPoint(x: inset, y: y - h))
        // The shoulders meet the bezel vertically and share a tangent with the dome.
        func point(_ x: CGFloat, _ vertical: CGFloat) -> CGPoint {
            CGPoint(x: inset + x * d, y: y + vertical * h)
        }
        path.addCurve(to: point(0.42, -0.60), control1: point(0, -0.78), control2: point(0.20, -0.69))
        path.addCurve(to: point(1, 0), control1: point(0.77, -0.457), control2: point(1, -0.26))
        path.addCurve(to: point(0.42, 0.60), control1: point(1, 0.26), control2: point(0.77, 0.457))
        path.addCurve(to: point(0, 1), control1: point(0.20, 0.69), control2: point(0, 0.78))
        path.addLine(to: CGPoint(x: 0, y: y + h))
        path.closeSubpath()
        return path
    }
}
