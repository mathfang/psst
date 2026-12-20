import Foundation

/// Function stays recognizable even as a mark shrinks into the call header.
enum NoticeShape: String, Codable, Hashable {
    case square, circle, triangle
}

enum NoticeAccent: String, Codable, Hashable {
    case category, binary, number, detail
}

struct QueueItem: Codable, Hashable, Identifiable {
    let id: String
    let shape: NoticeShape
    let accent: NoticeAccent
}
