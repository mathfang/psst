import ActivityKit
import SwiftUI
import WidgetKit

@main
struct PsstWidgetsBundle: WidgetBundle {
    var body: some Widget {
        PsstLiveActivity()
    }
}

/// Lock Screen and Dynamic Island. Any tap opens the call.
struct PsstLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PsstActivityAttributes.self) { context in
            ActivityCard(state: context.state)
                .activityBackgroundTint(Palette.surface)
                .activitySystemActionForegroundColor(Palette.ink)
                .widgetURL(DeepLink.call)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    QueueOrEmpty(items: state.queue)
                        .frame(maxHeight: .infinity)
                        .padding(.leading, 8)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CallControl(style: state.isUrgent ? .prominent : .pill, diameter: 44)
                        .padding(.trailing, 4)
                }
            } compactLeading: {
                QueueIndicator(items: Array(state.queue.suffix(3)), glyphSize: 8)
            } compactTrailing: {
                Image(systemName: "phone.fill")
                    .foregroundStyle(state.isUrgent ? Palette.green : Palette.ink)
            } minimal: {
                ShapeGlyph(
                    shape: state.queue.last?.shape ?? .circle,
                    color: Palette.color(for: state.queue.last?.accent),
                    size: 9
                )
            }
            .widgetURL(DeepLink.call)
        }
    }
}
