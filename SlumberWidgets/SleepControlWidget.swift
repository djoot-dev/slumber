import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Sleep Toggle Control

struct SleepControlProvider: ControlValueProvider {
    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        let activeSleep = try await TrackingManager.shared.fetchActiveEvent(type: .sleep)
        return activeSleep != nil
    }
}

struct SleepControlWidget: ControlWidget {
    static let kind = "SleepControlWidget"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: SleepControlProvider()) { isSleeping in
            ControlWidgetToggle(
                "Sleep",
                isOn: isSleeping,
                action: SetSleepStateIntent()
            ) { isOn in
                Label(
                    isOn ? "Sleeping" : "Awake",
                    systemImage: isOn ? "moon.zzz.fill" : "moon.fill"
                )
            }
        }
        .displayName("Sleep")
        .description("Start or stop tracking a sleep session.")
    }
}

// MARK: - Pause / Resume Sleep Control

struct PauseSleepControlState: Sendable {
    let isSleeping: Bool
    let isPaused: Bool
}

struct PauseSleepControlProvider: ControlValueProvider {
    var previewValue: PauseSleepControlState {
        PauseSleepControlState(isSleeping: true, isPaused: false)
    }

    func currentValue() async throws -> PauseSleepControlState {
        let activeSleep = try await TrackingManager.shared.fetchActiveEvent(type: .sleep)
        return PauseSleepControlState(
            isSleeping: activeSleep != nil,
            isPaused: activeSleep?.isPaused ?? false
        )
    }
}

struct PauseSleepControlWidget: ControlWidget {
    static let kind = "PauseSleepControlWidget"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind, provider: PauseSleepControlProvider()) { state in
            ControlWidgetButton(action: TogglePauseSleepIntent()) {
                Label(
                    state.isPaused ? "Resume Sleep" : "Pause Sleep",
                    systemImage: state.isPaused ? "play.circle.fill" : "pause.circle.fill"
                )
            }
        }
        .displayName("Pause or Resume Sleep")
        .description("Pause or resume the currently active sleep session.")
    }
}
