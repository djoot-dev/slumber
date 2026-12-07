import ActivityKit
import Foundation

/// ActivityKit attributes representing an active baby sleep session.
struct SleepActivityAttributes: ActivityAttributes {
    /// Dynamic state updated during an active sleep session.
    struct ContentState: Codable, Hashable {
        var startTime: Date
        var effectiveTimerStartDate: Date
        var isSleeping: Bool
        var isPaused: Bool
        var pausedElapsedSeconds: Int?
    }

    /// Identifier of the corresponding `TrackingEvent` in SwiftData.
    var eventID: UUID
    /// Identifier of the baby this sleep session belongs to, if known.
    var babyID: UUID?
    /// Display name of the baby (empty string if unnamed).
    var babyName: String
    /// Raw token for `BabyColor` to tint the Live Activity.
    var babyColorToken: String

    init(
        eventID: UUID,
        babyID: UUID? = nil,
        babyName: String = "",
        babyColorToken: String = BabyColor.amber.rawValue
    ) {
        self.eventID = eventID
        self.babyID = babyID
        self.babyName = babyName
        self.babyColorToken = babyColorToken
    }
}
