import SwiftUI

struct HomeView: View {
    @ObservedObject var session: CallSession

    @ObservedObject var activity: LiveActivityController

    @State private var studying = false
    @State private var reviewing = false

    private var waiting: [Scenario] {
        session.progress.pending.isEmpty ? session.progress.parked : session.progress.pending
    }

    private var headline: AttributedString {
        var text = AttributedString(waiting.count == 1 ? "1 psst needs your attention." : "\(waiting.count) pssts need your attention.")
        let count = session.progress.parked.count
        if count > 0 {
            var saved = AttributedString("\n\(count) saved for later")
            saved.foregroundColor = Color.white.opacity(0.55)
            text += saved
        }
        return text
    }

    var body: some View {
        home
            .fullScreenCover(isPresented: $studying) { SliderStudy() }
            .fullScreenCover(isPresented: $reviewing) { ReceiptsView(session: session) }
    }

    @ViewBuilder private var home: some View {
        if waiting.isEmpty {
            PsstScreen(message: "All sorted!", menuLabel: "Demo scenarios") {
                Button("Review results", systemImage: "checklist") { reviewing = true }
                demoActions
            } art: {
                Text("Nothing to see now. Pssts will collect here in the future.")
                    .font(.title2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 311)
                    .padding(.horizontal, 19)
                    .padding(.bottom, 53)
            } controls: {
                Menu {
                    Button("Review results", systemImage: "checklist") { reviewing = true }
                    demoActions
                } label: { callLabel }
                .psstButton()
            }
        } else {
            PsstScreen(message: headline, menuLabel: "Demo scenarios") {
                demoActions
            } art: {
                Color.clear
                    .frame(minHeight: 220)
                    .anchorPreference(key: QueueBounds.self, value: .bounds) { [.idle: $0] }
            } controls: {
                Button(action: session.start) { callLabel }
                    .psstButton(prominent: true)
                    .accessibilityHint("Starts a demo call. Nothing will be sent.")
            }
        }
    }

    private var callLabel: some View {
        Label("Call", systemImage: "phone.fill")
            .labelStyle(.titleAndIcon)
            .font(.body.weight(.medium))
            .padding(.horizontal, 14).frame(minHeight: 48)
    }

    @ViewBuilder private var demoActions: some View {
        Button("Slider study", systemImage: "dial.medium") { studying = true }
        DemoActions(session: session, activity: activity)
    }
}

private struct DemoActions: View {
    @ObservedObject var session: CallSession
    @ObservedObject var activity: LiveActivityController

    var body: some View {
        Section("Demo · Nothing will be sent") {
            Button("Restart demo", systemImage: "arrow.counterclockwise") { session.reset() }
            if activity.unavailable {
                Button("Retry Live Activity", systemImage: "arrow.clockwise") {
                    Task { await activity.show(session.snapshot, explicit: true) }
                }
            }
        }
        Section("Start with") {
            ForEach(Scenario.allCases) { scenario in
                Button(scenario.rawValue.capitalized) {
                    session.reset(beginningWith: scenario)
                    session.start()
                }
            }
        }
    }
}

private struct ReceiptsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var session: CallSession

    var body: some View {
        PsstScreen(message: "All sorted!", menuLabel: "Results") {
            Button("Done") { dismiss() }
        } art: {
            VStack(alignment: .leading, spacing: 17) {
                ForEach(session.progress.receipts.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: "checkmark").foregroundStyle(Palette.green)
                        Text(session.progress.receipts[i])
                    }
                }
                Text("Demo only. Nothing was sent or changed.")
                    .font(.body).foregroundStyle(.secondary)
            }
            .font(.title2.weight(.medium))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 19).padding(.top, 24)
        } controls: {
            Button("Done") { dismiss() }.padding(.horizontal, 16).frame(height: 48).psstButton()
        }
        .preferredColorScheme(.dark)
    }
}
