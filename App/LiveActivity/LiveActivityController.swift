import ActivityKit
import Foundation

/// Keeps one Live Activity in step with the queue.
@MainActor
final class LiveActivityController {
    private var activity: Activity<PsstActivityAttributes>?

    func show(_ state: PsstActivityAttributes.ContentState) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity {
            await activity.update(content)
        } else {
            activity = try? Activity.request(attributes: PsstActivityAttributes(), content: content)
        }
    }

    func end() async {
        await activity?.end(nil, dismissalPolicy: .immediate)
        activity = nil
    }
}
