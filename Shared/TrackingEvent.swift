import Foundation
import SwiftData

/// A persisted baby tracking session (e.g. sleep, and future feed/diaper events).
@Model
final class TrackingEvent {
    var id: UUID
    var type: EventType
    var startTime: Date
    var endTime: Date?
    var notes: String?
    var metadata: [String: String]

    /// Whether the event is currently ongoing (`endTime == nil`).
    var isActive: Bool {
        endTime == nil
    }

    init(
        id: UUID = UUID(),
        type: EventType,
        startTime: Date = Date(),
        endTime: Date? = nil,
        notes: String? = nil,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.type = type
        self.startTime = startTime
        self.endTime = endTime
        self.notes = notes
        self.metadata = metadata
    }
}
