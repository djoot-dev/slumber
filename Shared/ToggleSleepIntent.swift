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
        return .result()
    }
}
