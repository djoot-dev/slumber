import Foundation
import SwiftData
import UserNotifications
import WidgetKit

extension Notification.Name {
    /// Posted whenever per-baby sleep window notification preferences change on this device.
    static let slumberNotificationSettingsDidChange = Notification.Name("com.djoot-dev.slumber.notificationSettingsDidChange")
}

/// Manages local "sleep window opening" notifications across both the main app and widget/Live Activity extensions.
/// Notification preferences are intentionally stored locally per device in the shared App Group `UserDefaults`
/// (not synced via CloudKit) so each caregiver can independently choose which babies to get alerts for.
@MainActor
final class SleepNotificationManager {
    static let shared = SleepNotificationManager()

    static let sleepWindowCategoryID = "slumber.sleepWindow"
    static let startSleepActionID = "slumber.startSleep"
    static let babyIDUserInfoKey = "babyID"

    private static let enabledBabyIDsKey = "slumber.notifications.sleepWindowEnabledBabyIDs"
    private static let soundBabyIDsKey = "slumber.notifications.sleepWindowSoundBabyIDs"
    private static let requestIdentifierPrefix = "slumber.sleepWindow."

    private var defaults: UserDefaults {
        BabyProfileStore.userDefaults
    }

    private var center: UNUserNotificationCenter {
        UNUserNotificationCenter.current()
    }

    private init() {}

    // MARK: - Category Registration

    /// Registers the notification category with the "Start Sleep" quick action.
    func registerCategories() {
        let startSleepAction = UNNotificationAction(
            identifier: Self.startSleepActionID,
            title: String(localized: "Start Sleep"),
            options: []
        )

        let category = UNNotificationCategory(
            identifier: Self.sleepWindowCategoryID,
            actions: [startSleepAction],
            intentIdentifiers: [],
            options: []
        )

        center.setNotificationCategories([category])
    }

    // MARK: - Per-Baby Local Preferences

    func isEnabled(for babyID: UUID) -> Bool {
        loadIDSet(forKey: Self.enabledBabyIDsKey).contains(babyID.uuidString)
    }

    func playsSound(for babyID: UUID) -> Bool {
        loadIDSet(forKey: Self.soundBabyIDsKey).contains(babyID.uuidString)
    }

    func setEnabled(_ enabled: Bool, for babyID: UUID) {
        var ids = loadIDSet(forKey: Self.enabledBabyIDsKey)
        if enabled {
            ids.insert(babyID.uuidString)
        } else {
            ids.remove(babyID.uuidString)
        }
        saveIDSet(ids, forKey: Self.enabledBabyIDsKey)
        NotificationCenter.default.post(name: .slumberNotificationSettingsDidChange, object: nil)
    }

    func setPlaysSound(_ playsSound: Bool, for babyID: UUID) {
        var ids = loadIDSet(forKey: Self.soundBabyIDsKey)
        if playsSound {
            ids.insert(babyID.uuidString)
        } else {
            ids.remove(babyID.uuidString)
        }
        saveIDSet(ids, forKey: Self.soundBabyIDsKey)
        NotificationCenter.default.post(name: .slumberNotificationSettingsDidChange, object: nil)
    }

    func clearPreferences(for babyID: UUID) {
        var enabled = loadIDSet(forKey: Self.enabledBabyIDsKey)
        let removedEnabled = enabled.remove(babyID.uuidString) != nil
        if removedEnabled {
            saveIDSet(enabled, forKey: Self.enabledBabyIDsKey)
        }

        var sound = loadIDSet(forKey: Self.soundBabyIDsKey)
        let removedSound = sound.remove(babyID.uuidString) != nil
        if removedSound {
            saveIDSet(sound, forKey: Self.soundBabyIDsKey)
        }

        cancelNotifications(for: babyID)

        if removedEnabled || removedSound {
            NotificationCenter.default.post(name: .slumberNotificationSettingsDidChange, object: nil)
        }
    }

    // MARK: - Authorization

    func authorizationStatus() async -> UNAuthorizationStatus {
        let settings = await center.notificationSettings()
        return settings.authorizationStatus
    }

    /// Requests alert and sound permissions from iOS.
    /// Sound permission is requested up front so enabling the per-baby "Play Sound" toggle later works without re-prompting,
    /// while individual notifications remain completely silent when `content.sound == nil`.
    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    // MARK: - Scheduling

    func requestIdentifier(for babyID: UUID) -> String {
        "\(Self.requestIdentifierPrefix)\(babyID.uuidString)"
    }

    func cancelNotifications(for babyID: UUID) {
        let identifier = requestIdentifier(for: babyID)
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    /// Re-evaluates and reschedules sleep-window notifications for all babies in the given `ModelContext`.
    func rescheduleAll(in modelContext: ModelContext? = nil, referenceDate: Date = .now) async {
        let context = modelContext ?? SharedModelContainer.shared.container.mainContext
        let descriptor = FetchDescriptor<Baby>(
            sortBy: [
                SortDescriptor(\.sortOrder, order: .forward),
                SortDescriptor(\.createdAt, order: .forward)
            ]
        )

        guard let babies = try? context.fetch(descriptor) else { return }

        let status = await authorizationStatus()
        let isAuthorized = status == .authorized || status == .provisional || status == .ephemeral

        if !isAuthorized {
            for baby in babies {
                center.removePendingNotificationRequests(withIdentifiers: [requestIdentifier(for: baby.id)])
            }
            return
        }

        for baby in babies {
            await scheduleOrCancel(for: baby, in: context, referenceDate: referenceDate)
        }
    }

    /// Re-evaluates and reschedules the sleep-window notification for a single baby.
    func reschedule(for baby: Baby, in modelContext: ModelContext? = nil, referenceDate: Date = .now) async {
        let context = modelContext ?? SharedModelContainer.shared.container.mainContext
        let status = await authorizationStatus()
        let isAuthorized = status == .authorized || status == .provisional || status == .ephemeral

        guard isAuthorized else {
            center.removePendingNotificationRequests(withIdentifiers: [requestIdentifier(for: baby.id)])
            return
        }

        await scheduleOrCancel(for: baby, in: context, referenceDate: referenceDate)
    }

    /// Re-evaluates and reschedules by baby UUID (useful after an event deletion when only `babyID` is retained).
    func reschedule(forBabyID babyID: UUID, in modelContext: ModelContext? = nil, referenceDate: Date = .now) async {
        let context = modelContext ?? SharedModelContainer.shared.container.mainContext
        let descriptor = FetchDescriptor<Baby>(
            predicate: #Predicate { $0.id == babyID }
        )
        if let baby = try? context.fetch(descriptor).first {
            await reschedule(for: baby, in: context, referenceDate: referenceDate)
        } else {
            cancelNotifications(for: babyID)
        }
    }

    private func scheduleOrCancel(
        for baby: Baby,
        in modelContext: ModelContext,
        referenceDate: Date
    ) async {
        let babyID = baby.id
        let identifier = requestIdentifier(for: babyID)

        // Always clear any previously scheduled alert for this baby before deciding whether to schedule a new one.
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        guard isEnabled(for: babyID) else {
            center.removeDeliveredNotifications(withIdentifiers: [identifier])
            return
        }

        let sleepEvents = fetchSleepEvents(for: babyID, in: modelContext)
        guard let prediction = SleepPredictionEngine.predict(
            from: sleepEvents,
            birthDate: baby.birthDate,
            referenceDate: referenceDate
        ) else {
            return
        }

        switch prediction.state {
        case let .nextSleep(windowStart, windowEnd, targetTime, _, isBedtime):
            let delay = windowStart.timeIntervalSince(referenceDate)
            // Skip scheduling if the window has already opened.
            guard delay > 5 else { return }

            let content = UNMutableNotificationContent()
            content.title = isBedtime
                ? String(localized: "Bedtime window opening")
                : String(localized: "Nap window opening")
            content.body = notificationBody(
                for: baby,
                windowStart: windowStart,
                windowEnd: windowEnd,
                targetTime: targetTime,
                isBedtime: isBedtime
            )
            content.sound = playsSound(for: babyID) ? .default : nil
            content.interruptionLevel = .active
            content.categoryIdentifier = Self.sleepWindowCategoryID
            content.threadIdentifier = "slumber.baby.\(babyID.uuidString)"
            content.userInfo = [Self.babyIDUserInfoKey: babyID.uuidString]

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
            try? await center.add(request)

        case .expectedWake, .stale:
            // Baby is already asleep or tracking is stale — clear any stale delivered "window opening" alert.
            center.removeDeliveredNotifications(withIdentifiers: [identifier])
        }
    }

    private func fetchSleepEvents(for babyID: UUID, in modelContext: ModelContext) -> [TrackingEvent] {
        let descriptor = FetchDescriptor<TrackingEvent>(
            sortBy: [SortDescriptor(\.startTime, order: .forward)]
        )
        guard let allEvents = try? modelContext.fetch(descriptor) else {
            return []
        }
        return allEvents.filter { $0.type == .sleep && $0.baby?.id == babyID }
    }

    private func notificationBody(
        for baby: Baby,
        windowStart: Date,
        windowEnd: Date,
        targetTime: Date,
        isBedtime: Bool
    ) -> String {
        let startText = windowStart.formatted(date: .omitted, time: .shortened)
        let endText = windowEnd.formatted(date: .omitted, time: .shortened)
        let targetText = targetTime.formatted(date: .omitted, time: .shortened)

        if baby.hasName {
            if isBedtime {
                return String(localized: "\(baby.trimmedName)'s bedtime window is \(startText)–\(endText) (target ~\(targetText)).")
            } else {
                return String(localized: "\(baby.trimmedName)'s nap window is \(startText)–\(endText) (target ~\(targetText)).")
            }
        } else {
            return String(localized: "Good time to watch for sleepy cues: \(startText)–\(endText) (target ~\(targetText)).")
        }
    }

    // MARK: - Interactive Notification Action Handling

    /// Handles tapping an action on a delivered sleep-window notification (e.g. "Start Sleep").
    func handleNotificationResponse(_ response: UNNotificationResponse) async {
        guard response.actionIdentifier == Self.startSleepActionID else { return }

        let babyIDString = response.notification.request.content.userInfo[Self.babyIDUserInfoKey] as? String
        let babyID = babyIDString.flatMap(UUID.init(uuidString:))

        do {
            let targetBaby = try TrackingManager.shared.resolveBaby(id: babyID)
            let existingSleep = try await TrackingManager.shared.fetchActiveEvent(type: .sleep, for: targetBaby.id)
            if existingSleep == nil {
                _ = try await TrackingManager.shared.toggleEvent(type: .sleep, for: targetBaby.id)
                WidgetCenter.shared.reloadTimelines(ofKind: "SleepTrackerWidget")
                ControlCenter.shared.reloadAllControls()
            }
        } catch {
            // Ignore errors in background notification action handler.
        }
    }

    // MARK: - UserDefaults Helpers

    private func loadIDSet(forKey key: String) -> Set<String> {
        Set(defaults.stringArray(forKey: key) ?? [])
    }

    private func saveIDSet(_ ids: Set<String>, forKey key: String) {
        defaults.set(Array(ids).sorted(), forKey: key)
    }
}
