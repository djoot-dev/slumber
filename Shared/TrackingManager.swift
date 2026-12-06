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
        if let activeEvent = try await fetchActiveEvent(type: type) {
            activeEvent.endTime = Date()
            try modelContext.save()
            if type == .sleep {
                await endAllSleepLiveActivities()
            }
            return activeEvent
        }

        let newEvent = TrackingEvent(type: type, startTime: Date())
        modelContext.insert(newEvent)
        try modelContext.save()
        if type == .sleep {
            await startSleepLiveActivity(for: newEvent)
        }
        return newEvent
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

    private func startSleepLiveActivity(for event: TrackingEvent) async {
        await endAllSleepLiveActivities()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let attributes = SleepActivityAttributes(eventID: event.id)
        let contentState = SleepActivityAttributes.ContentState(
            startTime: event.startTime,
            isSleeping: true
        )
        let content = ActivityContent(state: contentState, staleDate: nil)

        _ = try? Activity<SleepActivityAttributes>.request(
            attributes: attributes,
            content: content,
            pushType: nil
        )
    }

    private func updateSleepLiveActivities(for event: TrackingEvent) async {
        let contentState = SleepActivityAttributes.ContentState(
            startTime: event.startTime,
            isSleeping: true
        )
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
