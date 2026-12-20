import ActivityKit
import Foundation

@MainActor final class LiveActivityController: ObservableObject {
    @Published private(set) var unavailable = false
    private typealias Demo = Activity<PsstActivityAttributes>
    private var activity: Demo?
    private var observedID: String?

    func show(_ state: PsstActivityAttributes.ContentState, explicit: Bool = false) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            unavailable = true
            return
        }
        let content = ActivityContent(state: state, staleDate: nil)
        let running = Demo.activities.filter { $0.activityState == .active || $0.activityState == .stale }
        if let existing = running.first {
            activity = existing
            observedID = existing.id
            unavailable = false
            await existing.update(content)
            return
        }
        // Respect a swipe to dismiss. A new activity can be started from Home.
        guard observedID == nil || explicit else { unavailable = true; return }
        do {
            let created = try Demo.request(attributes: PsstActivityAttributes(), content: content)
            activity = created
            observedID = created.id
            unavailable = false
        } catch { unavailable = true }
    }
}
