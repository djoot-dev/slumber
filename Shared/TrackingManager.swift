import ActivityKit
import Foundation
import SwiftData

extension Notification.Name {
    /// Posted whenever local `Baby` or `TrackingEvent` records are created, updated, or deleted.
    static let slumberLocalDataDidChange = Notification.Name("com.djoot-dev.slumber.localDataDidChange")
    /// Posted when a pump session is stopped from a Live Activity or widget and needs volume entry in-app.
    static let slumberPendingPumpVolumeDidChange = Notification.Name("com.djoot-dev.slumber.pendingPumpVolumeDidChange")
    /// Posted when the user changes the per-device baby display order.
    static let slumberBabyOrderDidChange = Notification.Name("com.djoot-dev.slumber.babyOrderDidChange")
}

/// Represents a local deletion that needs to be propagated to CloudKit by `CloudKitSyncManager`.
struct CloudSyncPendingDeletion: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case eventRecord
        case ownedBabyZone
        case leaveSharedBabyZone
    }

    let kind: Kind
    let recordName: String?
    let zoneName: String
    let zoneOwnerName: String?
    let isOwnedByCurrentUser: Bool
}

/// App-Group-backed queue of pending CloudKit deletions so mutations from both the app and widget extension are synced.
enum CloudSyncChangeQueue {
    private static let key = "slumber.cloudkit.pendingDeletions"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: SharedModelContainer.appGroupIdentifier) ?? .standard
    }

    static func enqueue(_ deletion: CloudSyncPendingDeletion) {
        var current = loadAll()
        if !current.contains(deletion) {
            current.append(deletion)
            save(current)
        }
    }

    static func loadAll() -> [CloudSyncPendingDeletion] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([CloudSyncPendingDeletion].self, from: data) else {
            return []
        }
        return decoded
    }

    static func remove(_ deletions: Set<CloudSyncPendingDeletion>) {
        guard !deletions.isEmpty else { return }
        let remaining = loadAll().filter { !deletions.contains($0) }
        save(remaining)
    }

    private static func save(_ deletions: [CloudSyncPendingDeletion]) {
        if let data = try? JSONEncoder().encode(deletions) {
            defaults.set(data, forKey: key)
        }
    }
}

/// Service responsible for creating, querying, updating, and deleting `Baby` and `TrackingEvent` records.
@MainActor
final class TrackingManager {
    static let shared = TrackingManager()

    private let modelContext: ModelContext

    init(modelContainer: ModelContainer = SharedModelContainer.shared.container) {
        self.modelContext = modelContainer.mainContext
    }

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    // MARK: - Babies & Migration

    /// Ensures at least one `Baby` exists (migrating legacy `BabyProfileStore.birthDate` and any
    /// orphaned `TrackingEvent` rows) and returns all babies ordered by `sortOrder` then `createdAt`.
    @discardableResult
    func fetchBabies() throws -> [Baby] {
        let descriptor = FetchDescriptor<Baby>(
            sortBy: [
                SortDescriptor(\.sortOrder, order: .forward),
                SortDescriptor(\.createdAt, order: .forward)
            ]
        )
        var babies = try modelContext.fetch(descriptor)
        var needsSave = false

        if babies.isEmpty {
            let migratedBaby = Baby(
                name: "",
                birthDate: BabyProfileStore.birthDate,
                colorToken: BabyColor.amber.rawValue,
                sortOrder: 0
            )
            modelContext.insert(migratedBaby)
            babies = [migratedBaby]
            needsSave = true
        }

        if let primaryBaby = babies.first {
            let orphanedDescriptor = FetchDescriptor<TrackingEvent>(
                predicate: #Predicate { $0.baby == nil }
            )
            let orphanedEvents = try modelContext.fetch(orphanedDescriptor)
            if !orphanedEvents.isEmpty {
                for event in orphanedEvents {
                    event.baby = primaryBaby
                }
                needsSave = true
            }
        }

        if needsSave {
            try modelContext.save()
        }

        return BabyProfileStore.ordered(babies)
    }

    /// Returns the `Baby` matching `id`, or `nil` if not found.
    func fetchBaby(id: UUID) throws -> Baby? {
        let babies = try fetchBabies()
        return babies.first { $0.id == id }
    }

    /// Resolves a target baby by optional `babyID`, falling back to the primary baby.
    @discardableResult
    func resolveBaby(id: UUID?) throws -> Baby {
        let babies = try fetchBabies()
        if let id, let match = babies.first(where: { $0.id == id }) {
            return match
        }
        return babies[0]
    }

    /// Creates and persists a new `Baby`.
    @discardableResult
    func addBaby(
        name: String,
        birthDate: Date?,
        color: BabyColor,
        trackDiapers: Bool = false,
        trackPumping: Bool = false,
        trackNursing: Bool = false,
        trackBottle: Bool = false
    ) throws -> Baby {
        let existing = try fetchBabies()
        let nextOrder = (existing.map(\.sortOrder).max() ?? -1) + 1
        let now = Date()
        let baby = Baby(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            birthDate: birthDate,
            colorToken: color.rawValue,
            sortOrder: nextOrder,
            createdAt: now,
            trackDiapers: trackDiapers,
            trackPumping: trackPumping,
            trackNursing: trackNursing,
            trackBottle: trackBottle,
            updatedAt: now,
            needsCloudSync: true
        )
        modelContext.insert(baby)
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)
        return baby
    }

    /// Updates an existing `Baby`'s profile fields.
    func updateBaby(
        _ baby: Baby,
        name: String,
        birthDate: Date?,
        color: BabyColor,
        trackDiapers: Bool? = nil,
        trackPumping: Bool? = nil,
        trackNursing: Bool? = nil,
        trackBottle: Bool? = nil
    ) throws {
        baby.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        baby.birthDate = birthDate
        baby.colorToken = color.rawValue
        if let trackDiapers {
            baby.trackDiapers = trackDiapers
        }
        if let trackPumping {
            baby.trackPumping = trackPumping
        }
        if let trackNursing {
            baby.trackNursing = trackNursing
        }
        if let trackBottle {
            baby.trackBottle = trackBottle
        }
        baby.updatedAt = Date()
        baby.needsCloudSync = true
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)
        let updatedBabyID = baby.id
        let context = modelContext
        Task {
            await SleepNotificationManager.shared.reschedule(forBabyID: updatedBabyID, in: context)
        }
    }

    /// Deletes a `Baby` and its associated events, ending any active Live Activities for that baby.
    func deleteBaby(_ baby: Baby) async throws {
        let babyID = baby.id
        let eventIDs = Set((baby.events ?? []).map(\.id))
        let zoneName = baby.resolvedCloudZoneName
        let zoneOwnerName = baby.cloudZoneOwnerName
        let isOwned = baby.isOwnedByCurrentUser

        CloudSyncChangeQueue.enqueue(
            CloudSyncPendingDeletion(
                kind: isOwned ? .ownedBabyZone : .leaveSharedBabyZone,
                recordName: nil,
                zoneName: zoneName,
                zoneOwnerName: zoneOwnerName,
                isOwnedByCurrentUser: isOwned
            )
        )

        modelContext.delete(baby)
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)
        SleepNotificationManager.shared.clearPreferences(for: babyID)
        BabyProfileStore.removeFromBabyDisplayOrder(babyID)

        for activity in Activity<SleepActivityAttributes>.activities {
            if activity.attributes.babyID == babyID || eventIDs.contains(activity.attributes.eventID) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        for activity in Activity<PumpActivityAttributes>.activities {
            if activity.attributes.babyID == babyID || eventIDs.contains(activity.attributes.eventID) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }

        // Keep at least one default baby record so tracking always stays zero-friction.
        _ = try fetchBabies()
    }

    // MARK: - Tracking Events

    /// Starts a new event of `type` for `babyID` (or the primary baby) if none is active,
    /// or ends the active one by setting `endTime = Date()`.
    @discardableResult
    func toggleEvent(type: EventType, for babyID: UUID? = nil) async throws -> TrackingEvent {
        let targetBaby = try resolveBaby(id: babyID)
        let now = Date()

        if let activeEvent = try await fetchActiveEvent(type: type, for: targetBaby.id) {
            if let pausedAt = activeEvent.pausedAt {
                if now > pausedAt {
                    var intervals = activeEvent.pauseIntervals
                    intervals.append(.init(start: pausedAt, end: now))
                    activeEvent.pauseIntervals = intervals
                }
                activeEvent.pausedAt = nil
            }
            activeEvent.endTime = now
            activeEvent.updatedAt = now
            activeEvent.needsCloudSync = true
            try modelContext.save()
            NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)
            if type == .sleep {
                await endSleepLiveActivities(matching: activeEvent.id, babyID: targetBaby.id)
                await SleepNotificationManager.shared.reschedule(for: targetBaby, in: modelContext)
            } else if type == .pump {
                await endPumpLiveActivities(matching: activeEvent.id, babyID: targetBaby.id)
            }
            return activeEvent
        }

        let newEvent = TrackingEvent(
            type: type,
            startTime: now,
            baby: targetBaby,
            updatedAt: now,
            needsCloudSync: true
        )
        modelContext.insert(newEvent)
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)
        if type == .sleep {
            await startSleepLiveActivity(for: newEvent, baby: targetBaby)
            await SleepNotificationManager.shared.reschedule(for: targetBaby, in: modelContext)
        } else if type == .pump {
            await startPumpLiveActivity(for: newEvent, baby: targetBaby)
        }
        return newEvent
    }

    /// Resumes the most recently ended sleep session for `babyID` (or the primary baby) if no sleep is
    /// currently active and the ended sleep finished within `maxGap` seconds.
    /// Records the awake gap between the previous `endTime` and `now` in `pauseIntervals`.
    @discardableResult
    func resumeLatestSleep(
        for babyID: UUID? = nil,
        maxGap: TimeInterval = 60 * 60,
        at now: Date = Date()
    ) async throws -> TrackingEvent? {
        let targetBaby = try resolveBaby(id: babyID)
        if try await fetchActiveEvent(type: .sleep, for: targetBaby.id) != nil {
            return nil
        }

        let recent = try await fetchRecentEvents(limit: 12, for: targetBaby.id)
        guard let latestEnded = recent
            .filter({ $0.type == .sleep && $0.endTime != nil })
            .max(by: { ($0.endTime ?? .distantPast) < ($1.endTime ?? .distantPast) }),
              let previousEnd = latestEnded.endTime,
              latestEnded.canResumeSleep(at: now, maxGap: maxGap) else {
            return nil
        }

        if now > previousEnd {
            var intervals = latestEnded.pauseIntervals
            intervals.append(.init(start: previousEnd, end: now))
            latestEnded.pauseIntervals = intervals
        }
        latestEnded.pausedAt = nil
        latestEnded.endTime = nil
        latestEnded.updatedAt = now
        latestEnded.needsCloudSync = true

        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)
        await startSleepLiveActivity(for: latestEnded, baby: targetBaby)
        await SleepNotificationManager.shared.reschedule(for: targetBaby, in: modelContext)
        return latestEnded
    }

    /// Removes a recorded awake gap from a sleep session, merging the time back into sleep duration.
    func removePauseInterval(_ interval: TrackingEvent.PauseInterval, from event: TrackingEvent) async throws {
        var intervals = event.pauseIntervals
        let previousCount = intervals.count
        intervals.removeAll { $0.id == interval.id }
        guard intervals.count != previousCount else { return }

        event.pauseIntervals = intervals
        event.updatedAt = Date()
        event.needsCloudSync = true
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)

        if event.type == .sleep && event.isActive {
            await updateSleepLiveActivities(for: event)
        }
    }

    /// Returns the currently active (ongoing) event for the given `type` (optionally scoped to `babyID`).
    func fetchActiveEvent(type: EventType, for babyID: UUID? = nil) async throws -> TrackingEvent? {
        _ = try fetchBabies()
        let descriptor = FetchDescriptor<TrackingEvent>(
            predicate: #Predicate { $0.endTime == nil },
            sortBy: [SortDescriptor(\.startTime, order: .reverse)]
        )
        let activeEvents = try modelContext.fetch(descriptor)
        return activeEvents.first { event in
            guard event.type == type else { return false }
            if let babyID {
                return event.baby?.id == babyID
            }
            return true
        }
    }

    /// Returns up to `limit` most recent events ordered by `startTime` descending (optionally scoped to `babyID`).
    func fetchRecentEvents(limit: Int, for babyID: UUID? = nil) async throws -> [TrackingEvent] {
        guard limit > 0 else { return [] }
        _ = try fetchBabies()

        var descriptor = FetchDescriptor<TrackingEvent>(
            sortBy: [SortDescriptor(\.startTime, order: .reverse)]
        )
        if babyID == nil {
            descriptor.fetchLimit = limit
            return try modelContext.fetch(descriptor)
        }

        descriptor.fetchLimit = max(limit * 3, 120)
        let allEvents = try modelContext.fetch(descriptor)
        return Array(allEvents.filter { $0.baby?.id == babyID }.prefix(limit))
    }

    /// Logs an instant diaper event for `babyID` (or the primary baby).
    @discardableResult
    func logDiaper(kind: DiaperKind, for babyID: UUID? = nil, at date: Date = Date()) throws -> TrackingEvent {
        let targetBaby = try resolveBaby(id: babyID)
        let event = TrackingEvent(
            type: .diaper,
            startTime: date,
            endTime: date,
            metadata: [TrackingEvent.MetadataKey.diaperKind: kind.rawValue],
            baby: targetBaby,
            updatedAt: date,
            needsCloudSync: true
        )
        modelContext.insert(event)
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)
        return event
    }

    /// Logs an instant nursing event for `babyID` (or the primary baby).
    @discardableResult
    func logNursing(side: NursingSide, for babyID: UUID? = nil, at date: Date = Date()) throws -> TrackingEvent {
        let targetBaby = try resolveBaby(id: babyID)
        let event = TrackingEvent(
            type: .nursing,
            startTime: date,
            endTime: date,
            metadata: [TrackingEvent.MetadataKey.nursingSide: side.rawValue],
            baby: targetBaby,
            updatedAt: date,
            needsCloudSync: true
        )
        modelContext.insert(event)
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)
        return event
    }

    /// Logs an instant bottle feeding event (in milliliters) for `babyID` and remembers the amount as default.
    @discardableResult
    func logBottle(volumeMl: Int, for babyID: UUID? = nil, at date: Date = Date()) throws -> TrackingEvent {
        let targetBaby = try resolveBaby(id: babyID)
        let clamped = max(0, min(VolumeUnit.maxBottleMl, volumeMl))
        let event = TrackingEvent(
            type: .bottle,
            startTime: date,
            endTime: date,
            metadata: [TrackingEvent.MetadataKey.bottleMl: String(clamped)],
            baby: targetBaby,
            updatedAt: date,
            needsCloudSync: true
        )
        BabyProfileStore.lastBottleMl = clamped
        modelContext.insert(event)
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)
        return event
    }

    /// Saves Left/Right pumping output (in milliliters) on a completed pump event and remembers the values as defaults.
    func updatePumpVolumes(_ event: TrackingEvent, leftMl: Int, rightMl: Int) throws {
        event.pumpLeftMl = leftMl
        event.pumpRightMl = rightMl
        event.updatedAt = Date()
        event.needsCloudSync = true
        BabyProfileStore.lastPumpLeftMl = leftMl
        BabyProfileStore.lastPumpRightMl = rightMl
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)
    }

    /// Updates the start and optional end times (and optional metadata) of an existing event and persists the change.
    func updateEvent(
        _ event: TrackingEvent,
        startTime: Date,
        endTime: Date?,
        metadata: [String: String]? = nil
    ) async throws {
        event.startTime = startTime
        event.endTime = endTime
        if let metadata {
            event.metadata = metadata
        }
        if let endTime {
            if let pausedAt = event.pausedAt {
                if endTime > pausedAt {
                    var intervals = event.pauseIntervals
                    intervals.append(.init(start: pausedAt, end: endTime))
                    event.pauseIntervals = intervals
                }
                event.pausedAt = nil
            }
            if !event.pauseIntervals.isEmpty {
                let clamped = event.pauseIntervals.compactMap { gap -> TrackingEvent.PauseInterval? in
                    let s = max(startTime, gap.start)
                    let e = min(endTime, gap.end)
                    return e > s ? .init(start: s, end: e) : nil
                }
                event.pauseIntervals = clamped
            } else {
                let maxSpan = max(0, endTime.timeIntervalSince(startTime))
                event.totalPausedDuration = min(event.totalPausedDuration, maxSpan)
            }
        } else if !event.pauseIntervals.isEmpty {
            let clamped = event.pauseIntervals.compactMap { gap -> TrackingEvent.PauseInterval? in
                let s = max(startTime, gap.start)
                return gap.end > s ? .init(start: s, end: gap.end) : nil
            }
            event.pauseIntervals = clamped
        }
        event.updatedAt = Date()
        event.needsCloudSync = true
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)

        if event.type == .sleep {
            if endTime != nil {
                await endSleepLiveActivities(matching: event.id, babyID: event.baby?.id)
            } else {
                await updateSleepLiveActivities(for: event)
            }
            if let baby = event.baby {
                await SleepNotificationManager.shared.reschedule(for: baby, in: modelContext)
            }
        } else if event.type == .pump {
            if endTime != nil {
                await endPumpLiveActivities(matching: event.id, babyID: event.baby?.id)
            } else {
                await updatePumpLiveActivities(for: event)
            }
        }
    }

    /// Deletes an event from the persistent store.
    func deleteEvent(_ event: TrackingEvent) async throws {
        let deletedEventID = event.id
        let babyID = event.baby?.id
        let eventType = event.type

        if let baby = event.baby {
            CloudSyncChangeQueue.enqueue(
                CloudSyncPendingDeletion(
                    kind: .eventRecord,
                    recordName: event.cloudRecordName,
                    zoneName: baby.resolvedCloudZoneName,
                    zoneOwnerName: baby.cloudZoneOwnerName,
                    isOwnedByCurrentUser: baby.isOwnedByCurrentUser
                )
            )
        }

        modelContext.delete(event)
        try modelContext.save()
        NotificationCenter.default.post(name: .slumberLocalDataDidChange, object: nil)

        if eventType == .sleep {
            await endSleepLiveActivities(matching: deletedEventID, babyID: babyID)
            if let babyID {
                await SleepNotificationManager.shared.reschedule(forBabyID: babyID, in: modelContext)
            }
        } else if eventType == .pump {
            await endPumpLiveActivities(matching: deletedEventID, babyID: babyID)
        }
    }

    // MARK: - Live Activities

    private func makeContentState(for event: TrackingEvent) -> SleepActivityAttributes.ContentState {
        let pausedElapsedSeconds: Int? = event.isPaused
            ? Int(event.duration(at: event.pausedAt ?? Date()))
            : nil

        return SleepActivityAttributes.ContentState(
            startTime: event.startTime,
            effectiveTimerStartDate: event.effectiveTimerStartDate,
            isSleeping: true,
            isPaused: event.isPaused,
            pausedElapsedSeconds: pausedElapsedSeconds
        )
    }

    private func startSleepLiveActivity(for event: TrackingEvent, baby: Baby) async {
        // End any stale Live Activity for this same baby, while preserving other babies' activities.
        await endSleepLiveActivities(matching: event.id, babyID: baby.id)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let attributes = SleepActivityAttributes(
            eventID: event.id,
            babyID: baby.id,
            babyName: baby.trimmedName,
            babyColorToken: baby.colorToken
        )
        let contentState = makeContentState(for: event)
        let content = ActivityContent(state: contentState, staleDate: nil)

        _ = try? Activity<SleepActivityAttributes>.request(
            attributes: attributes,
            content: content,
            pushType: nil
        )
    }

    private func updateSleepLiveActivities(for event: TrackingEvent) async {
        let contentState = makeContentState(for: event)
        let content = ActivityContent(state: contentState, staleDate: nil)

        for activity in Activity<SleepActivityAttributes>.activities where activity.attributes.eventID == event.id {
            await activity.update(content)
        }
    }

    private func endSleepLiveActivities(matching eventID: UUID, babyID: UUID?) async {
        for activity in Activity<SleepActivityAttributes>.activities {
            let matchesEvent = activity.attributes.eventID == eventID
            let matchesBaby = babyID != nil && activity.attributes.babyID == babyID
            let isLegacyUnscoped = activity.attributes.babyID == nil
            if matchesEvent || matchesBaby || isLegacyUnscoped {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func startPumpLiveActivity(for event: TrackingEvent, baby: Baby) async {
        await endPumpLiveActivities(matching: event.id, babyID: baby.id)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let attributes = PumpActivityAttributes(
            eventID: event.id,
            babyID: baby.id,
            babyName: baby.trimmedName,
            babyColorToken: baby.colorToken
        )
        let contentState = PumpActivityAttributes.ContentState(
            startTime: event.startTime,
            isPumping: true
        )
        let content = ActivityContent(state: contentState, staleDate: nil)

        _ = try? Activity<PumpActivityAttributes>.request(
            attributes: attributes,
            content: content,
            pushType: nil
        )
    }

    private func updatePumpLiveActivities(for event: TrackingEvent) async {
        let contentState = PumpActivityAttributes.ContentState(
            startTime: event.startTime,
            isPumping: true
        )
        let content = ActivityContent(state: contentState, staleDate: nil)

        for activity in Activity<PumpActivityAttributes>.activities where activity.attributes.eventID == event.id {
            await activity.update(content)
        }
    }

    private func endPumpLiveActivities(matching eventID: UUID, babyID: UUID?) async {
        for activity in Activity<PumpActivityAttributes>.activities {
            let matchesEvent = activity.attributes.eventID == eventID
            let matchesBaby = babyID != nil && activity.attributes.babyID == babyID
            if matchesEvent || matchesBaby {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
