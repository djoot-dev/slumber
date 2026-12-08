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

        return max(0, effectiveEnd.timeIntervalSince(startTime) - totalPausedDuration)
    }

    /// A shifted start date such that `referenceDate - effectiveTimerStartDate == duration(at: referenceDate)`
    /// when the session is actively running (not paused).
    var effectiveTimerStartDate: Date {
        startTime.addingTimeInterval(totalPausedDuration)
    }

    // MARK: - Typed Metadata Helpers

    enum MetadataKey {
        static let diaperKind = "diaperKind"
        static let nursingSide = "nursingSide"
        static let bottleMl = "bottleMl"
        static let pumpLeftMl = "pumpLeftMl"
        static let pumpRightMl = "pumpRightMl"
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
