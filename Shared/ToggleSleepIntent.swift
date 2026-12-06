import AppIntents
import WidgetKit

/// Toggles the active sleep tracking session and reloads all widget timelines.
struct ToggleSleepIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Toggle Sleep"
    static let description = IntentDescription("Starts or stops tracking a sleep session.")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult {
        try await TrackingManager.shared.toggleEvent(type: .sleep)
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        return .result()
    }
}

/// Pauses or resumes the active sleep tracking session and reloads all widget timelines.
struct TogglePauseSleepIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or Resume Sleep"
    static let description = IntentDescription("Pauses or resumes the currently active sleep session.")
    static let openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult {
        try await TrackingManager.shared.togglePause(type: .sleep)
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        return .result()
    }
}

/// Starts or stops sleep tracking from a Control Center toggle.
struct SetSleepStateIntent: SetValueIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Set Sleep Tracking"
    static let description = IntentDescription("Starts or stops tracking a sleep session.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Sleeping")
    var value: Bool

    @MainActor
    func perform() async throws -> some IntentResult {
        let activeSleep = try await TrackingManager.shared.fetchActiveEvent(type: .sleep)
        let isCurrentlySleeping = activeSleep != nil
        if value != isCurrentlySleeping {
            try await TrackingManager.shared.toggleEvent(type: .sleep)
        }
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        return .result()
    }
}
