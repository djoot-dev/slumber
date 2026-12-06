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
            return activeEvent
        }

        let newEvent = TrackingEvent(type: type, startTime: Date())
        modelContext.insert(newEvent)
        try modelContext.save()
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
    }

    /// Deletes an event from the persistent store.
    func deleteEvent(_ event: TrackingEvent) async throws {
        modelContext.delete(event)
        try modelContext.save()
    }
}
