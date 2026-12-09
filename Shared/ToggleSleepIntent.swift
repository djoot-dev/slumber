import AppIntents
import Foundation
import WidgetKit

// MARK: - Baby AppEntity

/// Lightweight `AppEntity` wrapper representing a `Baby` for Widgets, Control Center, and Siri/Shortcuts.
struct BabyEntity: AppEntity, Sendable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Baby"
    static let defaultQuery = BabyEntityQuery()

    let id: UUID
    let name: String
    let colorToken: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }

    init(id: UUID, name: String, colorToken: String = BabyColor.amber.rawValue) {
        self.id = id
        self.name = name
        self.colorToken = colorToken
    }
}

struct BabyEntityQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [BabyEntity.ID]) async throws -> [BabyEntity] {
        let babies = try TrackingManager.shared.fetchBabies()
        return babies.enumerated().compactMap { index, baby in
            guard identifiers.contains(baby.id) else { return nil }
            return BabyEntity(
                id: baby.id,
                name: baby.displayName(fallbackIndex: index),
                colorToken: baby.colorToken
            )
        }
    }

    @MainActor
    func suggestedEntities() async throws -> [BabyEntity] {
        let babies = try TrackingManager.shared.fetchBabies()
        return babies.enumerated().map { index, baby in
            BabyEntity(
                id: baby.id,
                name: baby.displayName(fallbackIndex: index),
                colorToken: baby.colorToken
            )
        }
    }

    @MainActor
    func defaultResult() async -> BabyEntity? {
        guard let babies = try? TrackingManager.shared.fetchBabies(),
              let first = babies.first else {
            return nil
        }
        return BabyEntity(
            id: first.id,
            name: first.displayName(fallbackIndex: 0),
            colorToken: first.colorToken
        )
    }
}

// MARK: - Widget & Control Configuration Intents

/// Configuration intent allowing a Home/Lock Screen widget to optionally pin to a specific baby.
struct SelectBabyWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Select Baby"
    static let description = IntentDescription("Choose which baby to display, or leave empty to show all automatically.")

    @Parameter(title: "Baby")
    var baby: BabyEntity?

    init() {}

    init(baby: BabyEntity?) {
        self.baby = baby
    }
}

/// Configuration intent allowing a Control Center toggle to optionally pin to a specific baby.
struct SelectBabyControlIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Select Baby"
    static let description = IntentDescription("Choose which baby this control tracks.")

    @Parameter(title: "Baby")
    var baby: BabyEntity?

    init() {}

    init(baby: BabyEntity?) {
        self.baby = baby
    }
}

// MARK: - Sleep Tracking Intents

/// Toggles the active sleep tracking session and reloads all widget timelines.
struct ToggleSleepIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Toggle Sleep"
    static let description = IntentDescription("Starts or stops tracking a sleep session.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Baby")
    var baby: BabyEntity?

    init() {}

    init(baby: BabyEntity?) {
        self.baby = baby
    }

    init(babyID: UUID?, babyName: String = "", colorToken: String = BabyColor.amber.rawValue) {
        if let babyID {
            self.baby = BabyEntity(
                id: babyID,
                name: babyName.isEmpty ? "Baby" : babyName,
                colorToken: colorToken
            )
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let targetBabyID: UUID?
        if let baby {
            targetBabyID = baby.id
        } else {
            let babies = try TrackingManager.shared.fetchBabies()
            if babies.count > 1 {
                let choices = babies.enumerated().map { index, item in
                    BabyEntity(
                        id: item.id,
                        name: item.displayName(fallbackIndex: index),
                        colorToken: item.colorToken
                    )
                }
                let selected = try await $baby.requestDisambiguation(among: choices)
                targetBabyID = selected.id
            } else {
                targetBabyID = babies.first?.id
            }
        }

        try await TrackingManager.shared.toggleEvent(type: .sleep, for: targetBabyID)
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

    @Parameter(title: "Baby")
    var baby: BabyEntity?

    init() {}

    init(baby: BabyEntity?) {
        self.baby = baby
    }

    init(babyID: UUID?, babyName: String = "", colorToken: String = BabyColor.amber.rawValue) {
        if let babyID {
            self.baby = BabyEntity(
                id: babyID,
                name: babyName.isEmpty ? "Baby" : babyName,
                colorToken: colorToken
            )
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let targetBabyID: UUID?
        if let baby {
            targetBabyID = baby.id
        } else {
            let babies = try TrackingManager.shared.fetchBabies()
            if babies.count > 1 {
                let choices = babies.enumerated().map { index, item in
                    BabyEntity(
                        id: item.id,
                        name: item.displayName(fallbackIndex: index),
                        colorToken: item.colorToken
                    )
                }
                let selected = try await $baby.requestDisambiguation(among: choices)
                targetBabyID = selected.id
            } else {
                targetBabyID = babies.first?.id
            }
        }

        try await TrackingManager.shared.togglePause(type: .sleep, for: targetBabyID)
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

    @Parameter(title: "Baby")
    var baby: BabyEntity?

    init() {}

    init(baby: BabyEntity?) {
        self.baby = baby
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let targetBaby = try TrackingManager.shared.resolveBaby(id: baby?.id)
        let activeSleep = try await TrackingManager.shared.fetchActiveEvent(type: .sleep, for: targetBaby.id)
        let isCurrentlySleeping = activeSleep != nil
        if value != isCurrentlySleeping {
            try await TrackingManager.shared.toggleEvent(type: .sleep, for: targetBaby.id)
        }
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        return .result()
    }
}

// MARK: - Quick Tracker AppEnums

nonisolated extension DiaperKind: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Diaper Type"
    static let caseDisplayRepresentations: [DiaperKind: DisplayRepresentation] = [
        .wet: "Wet",
        .dirty: "Dirty",
        .both: "Wet & Dirty"
    ]
}

nonisolated extension NursingSide: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Nursing Side"
    static let caseDisplayRepresentations: [NursingSide: DisplayRepresentation] = [
        .left: "Left",
        .right: "Right",
        .both: "Both"
    ]
}

// MARK: - Quick Tracker Intents

/// Logs an instant diaper change from a widget or shortcut and reloads all timelines.
struct LogDiaperIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Diaper"
    static let description = IntentDescription("Logs a wet, dirty, or both diaper change.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Type", default: .wet)
    var kind: DiaperKind

    @Parameter(title: "Baby")
    var baby: BabyEntity?

    init() {
        self.kind = .wet
    }

    init(
        kind: DiaperKind,
        babyID: UUID?,
        babyName: String = "",
        colorToken: String = BabyColor.amber.rawValue
    ) {
        self.kind = kind
        if let babyID {
            self.baby = BabyEntity(
                id: babyID,
                name: babyName.isEmpty ? "Baby" : babyName,
                colorToken: colorToken
            )
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let targetBaby = try TrackingManager.shared.resolveBaby(id: baby?.id)
        _ = try TrackingManager.shared.logDiaper(kind: kind, for: targetBaby.id)
        BabyProfileStore.recordWidgetFeedback(.diaper(kind), forBabyID: targetBaby.id)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// Logs an instant nursing feed (Left, Right, or Both) from a widget or shortcut.
struct LogNursingIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Nursing"
    static let description = IntentDescription("Logs a nursing session on the left, right, or both sides.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Side", default: .left)
    var side: NursingSide

    @Parameter(title: "Baby")
    var baby: BabyEntity?

    init() {
        self.side = .left
    }

    init(
        side: NursingSide,
        babyID: UUID?,
        babyName: String = "",
        colorToken: String = BabyColor.amber.rawValue
    ) {
        self.side = side
        if let babyID {
            self.baby = BabyEntity(
                id: babyID,
                name: babyName.isEmpty ? "Baby" : babyName,
                colorToken: colorToken
            )
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let targetBaby = try TrackingManager.shared.resolveBaby(id: baby?.id)
        _ = try TrackingManager.shared.logNursing(side: side, for: targetBaby.id)
        BabyProfileStore.recordWidgetFeedback(.nursing(side), forBabyID: targetBaby.id)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// Logs an instant bottle feed using the specified volume or the remembered default amount.
struct LogBottleIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Bottle"
    static let description = IntentDescription("Logs a bottle feed using your last amount or a specified volume.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Volume (ml)")
    var volumeMl: Int?

    @Parameter(title: "Baby")
    var baby: BabyEntity?

    init() {}

    init(
        volumeMl: Int? = nil,
        babyID: UUID?,
        babyName: String = "",
        colorToken: String = BabyColor.amber.rawValue
    ) {
        self.volumeMl = volumeMl
        if let babyID {
            self.baby = BabyEntity(
                id: babyID,
                name: babyName.isEmpty ? "Baby" : babyName,
                colorToken: colorToken
            )
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let targetBaby = try TrackingManager.shared.resolveBaby(id: baby?.id)
        let resolvedMl = volumeMl ?? BabyProfileStore.lastBottleMl
        _ = try TrackingManager.shared.logBottle(volumeMl: resolvedMl, for: targetBaby.id)
        BabyProfileStore.recordWidgetFeedback(.bottle, forBabyID: targetBaby.id)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// Starts or stops a pumping session from a widget or Live Activity and reloads all timelines.
struct TogglePumpIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Toggle Pumping"
    static let description = IntentDescription("Starts or stops a pumping session.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Baby")
    var baby: BabyEntity?

    init() {}

    init(baby: BabyEntity?) {
        self.baby = baby
    }

    init(
        babyID: UUID?,
        babyName: String = "",
        colorToken: String = BabyColor.amber.rawValue
    ) {
        if let babyID {
            self.baby = BabyEntity(
                id: babyID,
                name: babyName.isEmpty ? "Baby" : babyName,
                colorToken: colorToken
            )
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let targetBaby = try TrackingManager.shared.resolveBaby(id: baby?.id)
        try await TrackingManager.shared.toggleEvent(type: .pump, for: targetBaby.id)
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        return .result()
    }
}

/// Stops an active pumping session and opens Slumber directly to the pump volume entry card.
struct StopPumpAndOpenAppIntent: AppIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Pumping"
    static let description = IntentDescription("Stops the active pumping session and opens Slumber to log output volumes.")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Baby")
    var baby: BabyEntity?

    init() {}

    init(baby: BabyEntity?) {
        self.baby = baby
    }

    init(
        babyID: UUID?,
        babyName: String = "",
        colorToken: String = BabyColor.amber.rawValue
    ) {
        if let babyID {
            self.baby = BabyEntity(
                id: babyID,
                name: babyName.isEmpty ? "Baby" : babyName,
                colorToken: colorToken
            )
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let targetBaby = try TrackingManager.shared.resolveBaby(id: baby?.id)
        if let activePump = try await TrackingManager.shared.fetchActiveEvent(type: .pump, for: targetBaby.id) {
            let stoppedEvent = try await TrackingManager.shared.toggleEvent(type: .pump, for: targetBaby.id)
            BabyProfileStore.setPendingPumpVolume(eventID: stoppedEvent.id, forBabyID: targetBaby.id)
            NotificationCenter.default.post(name: .slumberPendingPumpVolumeDidChange, object: nil)
            _ = activePump
        }
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        return .result()
    }
}
