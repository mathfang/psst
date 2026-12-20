import SwiftUI

@main
struct PsstApp: App {
    @State private var session = CallSession(provider: SampleNoticeProvider(), performer: SimulatedPerformer())
    @State private var liveActivity = LiveActivityController()

    var body: some Scene {
        WindowGroup {
            RootView(session: session)
                .task { await session.load() }
                .task(id: session.snapshot) { await liveActivity.show(session.snapshot) }
                .onOpenURL { url in
                    if url == DeepLink.call { session.start() }
                }
        }
    }
}

/// Home when idle, the call while it runs.
struct RootView: View {
    let session: CallSession

    var body: some View {
        ZStack {
            Palette.backdrop.ignoresSafeArea()
            switch session.phase {
            case .idle:
                HomeView(session: session)
                    .transition(.opacity)
            case .asking, .performing:
                CallView(session: session)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.smooth, value: session.phase)
        .preferredColorScheme(.dark)
    }
}
