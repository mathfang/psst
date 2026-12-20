import Foundation

/// The three marks of the psst queue. Marks are positional: the n-th mark in a row is always the same shape.
enum NoticeShape: String, Codable, Hashable, CaseIterable {
    case circle, diamond, square

    static func at(_ position: Int) -> NoticeShape {
        allCases[position % allCases.count]
    }
}

/// What a notice is waiting on. The accent colors it wherever it shows.
enum NoticeAccent: String, Codable, Hashable {
    /// Green: someone needs a reply or a time.
    case reply
    /// Orange: a yes or no.
    case decision
}

/// One mark in the queue, as both the app and the Live Activity draw it.
struct QueueItem: Codable, Hashable, Identifiable {
    let id: String
    let shape: NoticeShape
    /// `nil` draws the mark in plain ink.
    let accent: NoticeAccent?
}
