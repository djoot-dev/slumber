import ActivityKit
import Foundation

/// ActivityKit attributes representing an active baby sleep session.
struct SleepActivityAttributes: ActivityAttributes {
    /// Dynamic state updated during an active sleep session.
    struct ContentState: Codable, Hashable {
        var startTime: Date
        var isSleeping: Bool
    }

    /// Identifier of the corresponding `TrackingEvent` in SwiftData.
    var eventID: UUID
}
