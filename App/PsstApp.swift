import SwiftUI

@main struct PsstApp: App {
    @StateObject private var session = CallSession()
    @StateObject private var voice = CallVoice()
    @StateObject private var activity = LiveActivityController()
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some Scene {
        WindowGroup {
            let phase = session.phase
            let pending = session.progress.pending
            let home = phase != .asking
            let waiting = home && pending.isEmpty ? session.progress.parked : pending
            ZStack {
                Palette.backdrop.ignoresSafeArea()
                switch session.phase {
                case .idle, .finished:
                    HomeView(session: session, activity: activity)
                        .task(id: voice.mode) {
                            // Preserve the final voice turn until playback has drained.
                            if session.phase == .finished && voice.mode == .silent { session.pause() }
                        }
                case .asking: CallView(session: session, voice: voice)
                }
            }
            .overlayPreferenceValue(QueueBounds.self) { anchors in
                GeometryReader { proxy in
                    QueueArtwork(items: waiting, home: home,
                                 bounds: anchors[home ? .idle : .asking].map { proxy[$0] })
                }
            }
            .preferredColorScheme(.dark)
            .animation(reduced ? nil : .easeOut(duration: 0.18), value: home)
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
