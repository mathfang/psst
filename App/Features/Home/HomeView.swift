import SwiftUI

struct HomeView: View {
    @ObservedObject var session: CallSession

    @ObservedObject var activity: LiveActivityController

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("psst").font(.largeTitle.bold()).tracking(-1)
                Spacer()
                Menu {
                    Button("Restart demo", systemImage: "arrow.counterclockwise") { session.reset() }
                    Section("Start with") {
                        ForEach(Scenario.allCases) { scenario in
                            Button(scenario.rawValue.capitalized) {
                                session.reset(beginningWith: scenario)
                                session.start()
                            }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                        .background(Palette.surface, in: Circle())
                }.accessibilityLabel("Demo scenarios")
            }
            Spacer()
            if activity.unavailable {
                Button("Retry Live Activity", systemImage: "arrow.clockwise") {
                    Task { await activity.show(session.snapshot, explicit: true) }
                }.font(.subheadline).frame(minHeight: 44).padding(.horizontal, 12)
                Text("Check Live Activities in Settings if unavailable.").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 12)
            }
            Text("Demo · Nothing will be sent")
                .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 12)
            ActivityCard(state: session.snapshot, onCall: { session.start() })
                .background(Palette.surface, in: Capsule())
            if !session.progress.parked.isEmpty {
                Text("\(session.progress.parked.count) saved for your next call")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 12)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 24).tint(.white)
    }
}

struct ReceiptsView: View {
    @ObservedObject var session: CallSession

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(session.progress.parked.isEmpty ? "Empty plate!" : "That’s it for now.")
                .font(.largeTitle.bold())
            Text("Demo complete. Nothing was sent or changed.").foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(session.progress.receipts, id: \.self) { value in
                        Label(value, systemImage: "checkmark").tint(Palette.green)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if !session.progress.parked.isEmpty {
                        Label("\(session.progress.parked.count) saved for later", systemImage: "clock")
                    }
                }
            }
            Button {
                session.pause()
            } label: {
                Text("Done").font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                    .background(Palette.control, in: Capsule())
            }.buttonStyle(PressableStyle())
        }.padding(28)
    }
}
