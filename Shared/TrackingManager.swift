import ActivityKit
import Foundation
import SwiftData

/// Service responsible for creating, querying, updating, and deleting `TrackingEvent` records.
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

    /// Starts a new event of `type` if none is active, or ends the active one by setting `endTime = Date()`.
    @discardableResult
    func toggleEvent(type: EventType) async throws -> TrackingEvent {
        let now = Date()
        if let activeEvent = try await fetchActiveEvent(type: type) {
            if let pausedAt = activeEvent.pausedAt {
                activeEvent.totalPausedDuration += max(0, now.timeIntervalSince(pausedAt))
                activeEvent.pausedAt = nil
            }
            activeEvent.endTime = now
            try modelContext.save()
            if type == .sleep {
                await endAllSleepLiveActivities()
            }
            return activeEvent
        }

        let newEvent = TrackingEvent(type: type, startTime: now)
        modelContext.insert(newEvent)
        try modelContext.save()
        if type == .sleep {
            await startSleepLiveActivity(for: newEvent)
        }
        return newEvent
    }

    /// Pauses the active event of `type` if running, or resumes it if paused.
    @discardableResult
    func togglePause(type: EventType) async throws -> TrackingEvent? {
        guard let activeEvent = try await fetchActiveEvent(type: type) else {
            return nil
        }

        let now = Date()
        if let pausedAt = activeEvent.pausedAt {
            activeEvent.totalPausedDuration += max(0, now.timeIntervalSince(pausedAt))
            activeEvent.pausedAt = nil
        } else {
            activeEvent.pausedAt = now
        }

        try modelContext.save()
        if type == .sleep {
            await updateSleepLiveActivities(for: activeEvent)
        }
        return activeEvent
    }

    /// Returns the currently active (ongoing) event for the given `type`, if one exists.
    func fetchActiveEvent(type: EventType) async throws -> TrackingEvent? {
        let descriptor = FetchDescriptor<TrackingEvent>(
            predicate: #Predicate { $0.endTime == nil },
            sortBy: [SortDescriptor(\.startTime, order: .reverse)]
        )
        let activeEvents = try modelContext.fetch(descriptor)
        return activeEvents.first { $0.type == type }
    }

    /// Returns up to `limit` most recent events ordered by `startTime` descending.
    func fetchRecentEvents(limit: Int) async throws -> [TrackingEvent] {
        guard limit > 0 else { return [] }

        var descriptor = FetchDescriptor<TrackingEvent>(
            sortBy: [SortDescriptor(\.startTime, order: .reverse)]
        )
        descriptor.fetchLimit = limit
        return try modelContext.fetch(descriptor)
    }

    /// Updates the start and optional end times of an existing event and persists the change.
    func updateEvent(_ event: TrackingEvent, startTime: Date, endTime: Date?) async throws {
        event.startTime = startTime
        event.endTime = endTime
        if let endTime {
            if let pausedAt = event.pausedAt {
                event.totalPausedDuration += max(0, endTime.timeIntervalSince(pausedAt))
                event.pausedAt = nil
            }
            let maxSpan = max(0, endTime.timeIntervalSince(startTime))
            event.totalPausedDuration = min(event.totalPausedDuration, maxSpan)
        }
        try modelContext.save()

        if event.type == .sleep {
            if endTime != nil {
                await endAllSleepLiveActivities()
            } else {
                await updateSleepLiveActivities(for: event)
            }
        }
    }

    /// Deletes an event from the persistent store.
    func deleteEvent(_ event: TrackingEvent) async throws {
        let isActiveSleep = event.type == .sleep && event.isActive
        let deletedEventID = event.id
        modelContext.delete(event)
        try modelContext.save()

        if isActiveSleep {
            await endAllSleepLiveActivities()
        } else if event.type == .sleep {
            await endSleepLiveActivities(matching: deletedEventID)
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

    private func startSleepLiveActivity(for event: TrackingEvent) async {
        await endAllSleepLiveActivities()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let attributes = SleepActivityAttributes(eventID: event.id)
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

        for activity in Activity<SleepActivityAttributes>.activities {
            await activity.update(content)
        }
    }

    private func endAllSleepLiveActivities() async {
        for activity in Activity<SleepActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func endSleepLiveActivities(matching eventID: UUID) async {
        for activity in Activity<SleepActivityAttributes>.activities where activity.attributes.eventID == eventID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
