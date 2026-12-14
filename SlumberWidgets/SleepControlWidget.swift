import AppIntents
import SwiftData
import SwiftUI
import WidgetKit

// MARK: - Sleep Toggle Control

struct SleepControlState: Sendable {
    let isSleeping: Bool
    let baby: BabyEntity?
    let label: String
}

struct SleepControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: SelectBabyControlIntent) -> SleepControlState {
        SleepControlState(
            isSleeping: false,
            baby: configuration.baby,
            label: configuration.baby?.name ?? String(localized: "Sleep")
        )
    }

    @MainActor
    func currentValue(configuration: SelectBabyControlIntent) async throws -> SleepControlState {
        let container = try SharedModelContainer.makeFreshContainer()
        let manager = TrackingManager(modelContext: ModelContext(container))
        let targetBaby = try manager.resolveBaby(id: configuration.baby?.id)
        let activeSleep = try await manager.fetchActiveEvent(type: .sleep, for: targetBaby.id)
        let entity = BabyEntity(
            id: targetBaby.id,
            name: targetBaby.displayName(),
            colorToken: targetBaby.colorToken
        )
        let label = targetBaby.hasName ? targetBaby.trimmedName : String(localized: "Sleep")
        return SleepControlState(
            isSleeping: activeSleep != nil,
            baby: entity,
            label: label
        )
    }
}

struct SleepControlWidget: ControlWidget {
    static let kind = "SleepControlWidget"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(
            kind: Self.kind,
            provider: SleepControlProvider()
        ) { state in
            ControlWidgetToggle(
                state.label,
                isOn: state.isSleeping,
                action: SetSleepStateIntent(baby: state.baby)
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
    let baby: BabyEntity?
}

struct PauseSleepControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: SelectBabyControlIntent) -> PauseSleepControlState {
        PauseSleepControlState(isSleeping: true, isPaused: false, baby: configuration.baby)
    }

    @MainActor
    func currentValue(configuration: SelectBabyControlIntent) async throws -> PauseSleepControlState {
        let container = try SharedModelContainer.makeFreshContainer()
        let manager = TrackingManager(modelContext: ModelContext(container))
        let targetBaby = try manager.resolveBaby(id: configuration.baby?.id)
        let activeSleep = try await manager.fetchActiveEvent(type: .sleep, for: targetBaby.id)
        let entity = BabyEntity(
            id: targetBaby.id,
            name: targetBaby.displayName(),
            colorToken: targetBaby.colorToken
        )
        return PauseSleepControlState(
            isSleeping: activeSleep != nil,
            isPaused: activeSleep?.isPaused ?? false,
            baby: entity
        )
    }
}

struct PauseSleepControlWidget: ControlWidget {
    static let kind = "PauseSleepControlWidget"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(
            kind: Self.kind,
            provider: PauseSleepControlProvider()
        ) { state in
            ControlWidgetButton(action: TogglePauseSleepIntent(baby: state.baby)) {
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
