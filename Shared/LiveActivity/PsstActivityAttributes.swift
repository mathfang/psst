import ActivityKit
import Foundation

/// The Live Activity's data. Everything it draws comes from `ContentState`.
struct PsstActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Display order: oldest at the left, the next notice at the right.
        var queue: [QueueItem]
        /// Urgent shows the round green call button, calm the grey Call pill.
        var isUrgent: Bool

        static let empty = ContentState(queue: [], isUrgent: false)
    }
}

/// Links the Live Activity and widgets open in the app.
enum DeepLink {
    static let call = URL(string: "psst://call")!
}
