import SwiftUI

@main struct PsstApp: App {
    @StateObject private var session = CallSession()
    @StateObject private var voice = CallVoice()
    @StateObject private var activity = LiveActivityController()
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some Scene {
        WindowGroup {
            ZStack {
                Palette.backdrop.ignoresSafeArea()
                switch session.phase {
                case .idle: HomeView(session: session, activity: activity)
                case .asking, .performing: CallView(session: session, voice: voice)
                case .finished: ReceiptsView(session: session)
                }
            }
            .preferredColorScheme(.dark)
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: session.phase == .idle)
            .task(id: session.snapshot) { await activity.show(session.snapshot) }
            .onChange(of: session.revision) { voice.update() }
            .onChange(of: scene) {
                if scene == .background { voice.stop() }
                if scene == .active { Task { await activity.show(session.snapshot) } }
            }
            .onOpenURL { if $0 == DeepLink.call { session.start() } }
        }
    }
}
