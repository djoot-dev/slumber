import Foundation

/// Represents the category of a tracked baby event.
///
/// Backed by `String` and conforming to `Codable` for SwiftData persistence
/// and extensibility when new tracking types (e.g. `.feed`, `.diaper`) are added.
enum EventType: String, Codable, CaseIterable, Identifiable, Sendable {
    case sleep

    // Future event types:
    // case feed
    // case diaper

    var id: String { rawValue }
}
