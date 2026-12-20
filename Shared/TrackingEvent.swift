import Foundation
import SwiftData

/// A persisted baby tracking session (e.g. sleep, and future feed/diaper events).
/// All non-optional attributes have default values and relationships are optional for future CloudKit sharing (`CKShare`) compatibility.
@Model
final class TrackingEvent {
    var id: UUID = UUID()
    var type: EventType = EventType.sleep
    var startTime: Date = Date()
    var endTime: Date?
    var notes: String?
    var metadata: [String: String] = [:]
    var pausedAt: Date?
    var totalPausedDuration: TimeInterval = 0
    var baby: Baby?

    // MARK: - CloudKit Sync Metadata

    var cloudSystemFields: Data? = nil
    var updatedAt: Date = Date()
    var needsCloudSync: Bool = true

    var cloudRecordName: String {
        "event-\(id.uuidString)"
    }

    /// Whether the event is currently ongoing (`endTime == nil`).
    var isActive: Bool {
        endTime == nil
    }

    /// Whether the active event is currently paused.
    var isPaused: Bool {
        isActive && pausedAt != nil
    }

    /// Total paused/awake duration recorded inside this session.
    var effectivePausedDuration: TimeInterval {
        let intervals = pauseIntervals
        if !intervals.isEmpty {
            return intervals.reduce(0) { $0 + $1.duration }
        }
        return totalPausedDuration
    }

    /// The effective sleep duration at `referenceDate`, excluding any paused intervals.
    func duration(at referenceDate: Date = Date()) -> TimeInterval {
        let effectiveEnd: Date
        if let endTime {
            effectiveEnd = endTime
        } else if let pausedAt {
            effectiveEnd = pausedAt
        } else {
            effectiveEnd = referenceDate
        }

        return max(0, effectiveEnd.timeIntervalSince(startTime) - effectivePausedDuration)
    }

    /// A shifted start date such that `referenceDate - effectiveTimerStartDate == duration(at: referenceDate)`
    /// when the session is actively running (not paused).
    var effectiveTimerStartDate: Date {
        startTime.addingTimeInterval(effectivePausedDuration)
    }

    // MARK: - Typed Metadata Helpers

    /// Represents a recorded awake gap within a sleep session created when resuming an ended sleep.
    struct PauseInterval: Codable, Hashable, Sendable, Identifiable {
        var id: String { "\(start.timeIntervalSince1970)-\(end.timeIntervalSince1970)" }
        let start: Date
        let end: Date

        var duration: TimeInterval {
            max(0, end.timeIntervalSince(start))
        }
    }

    enum MetadataKey {
        static let diaperKind = "diaperKind"
        static let nursingSide = "nursingSide"
        static let bottleMl = "bottleMl"
        static let pumpLeftMl = "pumpLeftMl"
        static let pumpRightMl = "pumpRightMl"
        static let pauseIntervals = "pauseIntervals"
    }

    /// Recorded awake gaps inside a sleep session, sorted by start time.
    var pauseIntervals: [PauseInterval] {
        get {
            guard !isDetachedOrDeleted,
                  let raw = metadata[MetadataKey.pauseIntervals],
                  let data = raw.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([PauseInterval].self, from: data) else {
                return []
            }
            return decoded.sorted { $0.start < $1.start }
        }
        set {
            guard !isDetachedOrDeleted else { return }
            let sorted = newValue
                .filter { $0.end > $0.start }
                .sorted { $0.start < $1.start }
            if sorted.isEmpty {
                metadata.removeValue(forKey: MetadataKey.pauseIntervals)
                totalPausedDuration = 0
            } else if let data = try? JSONEncoder().encode(sorted),
                      let json = String(data: data, encoding: .utf8) {
                metadata[MetadataKey.pauseIntervals] = json
                totalPausedDuration = sorted.reduce(0) { $0 + $1.duration }
            }
        }
    }

    /// Clamped asleep segments between `startTime` and `endTime` (or `referenceDate` if ongoing),
    /// subtracting any recorded `pauseIntervals`.
    func asleepSegments(at referenceDate: Date = Date()) -> [DateInterval] {
        let effectiveEnd: Date
        if let endTime {
            effectiveEnd = endTime
        } else if let pausedAt {
            effectiveEnd = pausedAt
        } else {
            effectiveEnd = referenceDate
        }
        guard effectiveEnd > startTime else { return [] }

        let gaps = pauseIntervals
            .map { (start: max(startTime, $0.start), end: min(effectiveEnd, $0.end)) }
            .filter { $0.end > $0.start }
            .sorted { $0.start < $1.start }

        guard !gaps.isEmpty else {
            return [DateInterval(start: startTime, end: effectiveEnd)]
        }

        var segments: [DateInterval] = []
        var cursor = startTime
        for gap in gaps {
            if gap.start > cursor {
                segments.append(DateInterval(start: cursor, end: gap.start))
            }
            cursor = max(cursor, gap.end)
        }
        if effectiveEnd > cursor {
            segments.append(DateInterval(start: cursor, end: effectiveEnd))
        }
        return segments
    }

    /// Whether a completed sleep event can be resumed within `maxGap` seconds of ending.
    func canResumeSleep(at referenceDate: Date = Date(), maxGap: TimeInterval = 30 * 60) -> Bool {
        guard type == .sleep, let endTime else { return false }
        let elapsed = referenceDate.timeIntervalSince(endTime)
        return elapsed >= 0 && elapsed <= maxGap
    }

    /// Returns `true` when this SwiftData model has been deleted or detached from its `ModelContext`,
    /// in which case reading faulted attributes (such as `metadata`) would trap.
    var isDetachedOrDeleted: Bool {
        isDeleted || (modelContext == nil && persistentModelID.storeIdentifier != nil)
    }

    var diaperKind: DiaperKind? {
        get {
            guard !isDetachedOrDeleted,
                  let raw = metadata[MetadataKey.diaperKind] else { return nil }
            return DiaperKind(rawValue: raw)
        }
        set {
            guard !isDetachedOrDeleted else { return }
            if let newValue {
                metadata[MetadataKey.diaperKind] = newValue.rawValue
            } else {
                metadata.removeValue(forKey: MetadataKey.diaperKind)
            }
        }
    }

    var nursingSide: NursingSide? {
        get {
            guard !isDetachedOrDeleted,
                  let raw = metadata[MetadataKey.nursingSide] else { return nil }
            return NursingSide(rawValue: raw)
        }
        set {
            guard !isDetachedOrDeleted else { return }
            if let newValue {
                metadata[MetadataKey.nursingSide] = newValue.rawValue
            } else {
                metadata.removeValue(forKey: MetadataKey.nursingSide)
            }
        }
    }

    var bottleMl: Int? {
        get {
            guard !isDetachedOrDeleted else { return nil }
            return metadata[MetadataKey.bottleMl].flatMap(Int.init)
        }
        set {
            guard !isDetachedOrDeleted else { return }
            if let newValue {
                metadata[MetadataKey.bottleMl] = String(max(0, newValue))
            } else {
                metadata.removeValue(forKey: MetadataKey.bottleMl)
            }
        }
    }

    var pumpLeftMl: Int? {
        get {
            guard !isDetachedOrDeleted else { return nil }
            return metadata[MetadataKey.pumpLeftMl].flatMap(Int.init)
        }
        set {
            guard !isDetachedOrDeleted else { return }
            if let newValue {
                metadata[MetadataKey.pumpLeftMl] = String(max(0, newValue))
            } else {
                metadata.removeValue(forKey: MetadataKey.pumpLeftMl)
            }
        }
    }

    var pumpRightMl: Int? {
        get {
            guard !isDetachedOrDeleted else { return nil }
            return metadata[MetadataKey.pumpRightMl].flatMap(Int.init)
        }
        set {
            guard !isDetachedOrDeleted else { return }
            if let newValue {
                metadata[MetadataKey.pumpRightMl] = String(max(0, newValue))
            } else {
                metadata.removeValue(forKey: MetadataKey.pumpRightMl)
            }
        }
    }

    var pumpTotalMl: Int? {
        guard !isDetachedOrDeleted else { return nil }
        guard pumpLeftMl != nil || pumpRightMl != nil else { return nil }
        return (pumpLeftMl ?? 0) + (pumpRightMl ?? 0)
    }

    init(
        id: UUID = UUID(),
        type: EventType,
        startTime: Date = Date(),
        endTime: Date? = nil,
        notes: String? = nil,
        metadata: [String: String] = [:],
        pausedAt: Date? = nil,
        totalPausedDuration: TimeInterval = 0,
        baby: Baby? = nil,
        cloudSystemFields: Data? = nil,
        updatedAt: Date = Date(),
        needsCloudSync: Bool = true
    ) {
        self.id = id
        self.type = type
        self.startTime = startTime
        self.endTime = endTime
        self.notes = notes
        self.metadata = metadata
        self.pausedAt = pausedAt
        self.totalPausedDuration = totalPausedDuration
        self.baby = baby
        self.cloudSystemFields = cloudSystemFields
        self.updatedAt = updatedAt
        self.needsCloudSync = needsCloudSync
    }
}
