import Foundation

/// Short-lived confirmation marker written by widget instant-log intents so WidgetKit can flash feedback.
struct WidgetInstantLogFeedback: Codable, Hashable, Sendable {
    enum Kind: Codable, Hashable, Sendable {
        case diaper(DiaperKind)
        case nursing(NursingSide)
        case bottle
    }

    let kind: Kind
    let loggedAt: Date
}

/// Stores and formats the baby's profile (currently birth date) in the shared App Group container
/// so both the main app and `SlumberWidgets` can use age-aware sleep predictions.
enum BabyProfileStore {
    static let birthDateKey = "babyBirthDateTimestamp"
    static let volumeUnitKey = "slumberVolumeUnit"
    static let lastPumpLeftMlKey = "slumberLastPumpLeftMl"
    static let lastPumpRightMlKey = "slumberLastPumpRightMl"
    static let lastBottleMlKey = "slumberLastBottleMl"
    static let pendingPumpVolumesKey = "slumberPendingPumpVolumes"
    static let widgetInstantLogFeedbackKey = "slumberWidgetInstantLogFeedback"
    static let babyDisplayOrderKey = "slumberBabyDisplayOrder"

    /// Per-device preferred order of baby IDs stored in the shared App Group container.
    /// Keeps each caregiver's ordering local without overwriting CloudKit `sortOrder`.
    static var babyDisplayOrder: [UUID] {
        get {
            guard let raw = userDefaults.array(forKey: babyDisplayOrderKey) as? [String] else {
                return []
            }
            return raw.compactMap(UUID.init(uuidString:))
        }
        set {
            userDefaults.set(newValue.map(\.uuidString), forKey: babyDisplayOrderKey)
        }
    }

    /// Returns `babies` sorted according to the per-device `babyDisplayOrder`, preserving the input
    /// order for any babies not yet recorded in the list (such as newly added or accepted babies).
    static func ordered(_ babies: [Baby], using order: [UUID]? = nil) -> [Baby] {
        let preferredOrder = order ?? babyDisplayOrder
        guard !preferredOrder.isEmpty, babies.count > 1 else {
            return babies
        }
        let rankByID = Dictionary(
            uniqueKeysWithValues: preferredOrder.enumerated().map { ($0.element, $0.offset) }
        )
        return babies.enumerated().sorted { lhs, rhs in
            let lhsRank = rankByID[lhs.element.id]
            let rhsRank = rankByID[rhs.element.id]
            switch (lhsRank, rhsRank) {
            case let (l?, r?):
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                return lhs.offset < rhs.offset
            }
        }.map(\.element)
    }

    /// Removes a deleted baby's ID from the stored per-device display order.
    static func removeFromBabyDisplayOrder(_ babyID: UUID) {
        let current = babyDisplayOrder
        let filtered = current.filter { $0 != babyID }
        if filtered.count != current.count {
            babyDisplayOrder = filtered
        }
    }

    static var userDefaults: UserDefaults {
        UserDefaults(suiteName: SharedModelContainer.appGroupIdentifier) ?? .standard
    }

    static var volumeUnit: VolumeUnit {
        get {
            guard let raw = userDefaults.string(forKey: volumeUnitKey),
                  let unit = VolumeUnit(rawValue: raw) else {
                return .defaultForLocale
            }
            return unit
        }
        set {
            userDefaults.set(newValue.rawValue, forKey: volumeUnitKey)
        }
    }

    static var lastPumpLeftMl: Int {
        get {
            guard userDefaults.object(forKey: lastPumpLeftMlKey) != nil else { return 60 }
            return max(0, min(VolumeUnit.maxPerSideMl, userDefaults.integer(forKey: lastPumpLeftMlKey)))
        }
        set {
            userDefaults.set(max(0, min(VolumeUnit.maxPerSideMl, newValue)), forKey: lastPumpLeftMlKey)
        }
    }

    static var lastPumpRightMl: Int {
        get {
            guard userDefaults.object(forKey: lastPumpRightMlKey) != nil else { return 60 }
            return max(0, min(VolumeUnit.maxPerSideMl, userDefaults.integer(forKey: lastPumpRightMlKey)))
        }
        set {
            userDefaults.set(max(0, min(VolumeUnit.maxPerSideMl, newValue)), forKey: lastPumpRightMlKey)
        }
    }

    static var lastBottleMl: Int {
        get {
            guard userDefaults.object(forKey: lastBottleMlKey) != nil else { return 120 }
            return max(0, min(VolumeUnit.maxBottleMl, userDefaults.integer(forKey: lastBottleMlKey)))
        }
        set {
            userDefaults.set(max(0, min(VolumeUnit.maxBottleMl, newValue)), forKey: lastBottleMlKey)
        }
    }

    /// Records a recently stopped pump event so the main app opens directly to its volume entry form.
    static func setPendingPumpVolume(eventID: UUID, forBabyID babyID: UUID) {
        var stored = userDefaults.dictionary(forKey: pendingPumpVolumesKey) as? [String: String] ?? [:]
        stored[babyID.uuidString] = eventID.uuidString
        userDefaults.set(stored, forKey: pendingPumpVolumesKey)
    }

    /// Returns and clears any pending pump volume entries queued by Live Activities or widgets.
    static func consumePendingPumpVolumes() -> [UUID: UUID] {
        guard let stored = userDefaults.dictionary(forKey: pendingPumpVolumesKey) as? [String: String],
              !stored.isEmpty else {
            return [:]
        }
        userDefaults.removeObject(forKey: pendingPumpVolumesKey)
        var result: [UUID: UUID] = [:]
        for (babyKey, eventValue) in stored {
            if let babyID = UUID(uuidString: babyKey),
               let eventID = UUID(uuidString: eventValue) {
                result[babyID] = eventID
            }
        }
        return result
    }

    /// Stores a short-lived confirmation stamp so widgets can flash a green checkmark after an instant log.
    static func recordWidgetFeedback(
        _ kind: WidgetInstantLogFeedback.Kind,
        forBabyID babyID: UUID,
        at date: Date = Date()
    ) {
        var stored = loadAllWidgetFeedback()
        stored[babyID.uuidString] = WidgetInstantLogFeedback(kind: kind, loggedAt: date)
        if let data = try? JSONEncoder().encode(stored) {
            userDefaults.set(data, forKey: widgetInstantLogFeedbackKey)
        }
    }

    /// Returns the most recent instant-log feedback for `babyID` if it occurred within `window` seconds of `referenceDate`.
    static func recentWidgetFeedback(
        forBabyID babyID: UUID,
        at referenceDate: Date = Date(),
        window: TimeInterval = 1.5
    ) -> WidgetInstantLogFeedback? {
        guard let feedback = loadAllWidgetFeedback()[babyID.uuidString] else { return nil }
        let age = referenceDate.timeIntervalSince(feedback.loggedAt)
        guard age >= -1.0 && age <= window else { return nil }
        return feedback
    }

    private static func loadAllWidgetFeedback() -> [String: WidgetInstantLogFeedback] {
        guard let data = userDefaults.data(forKey: widgetInstantLogFeedbackKey),
              let decoded = try? JSONDecoder().decode([String: WidgetInstantLogFeedback].self, from: data) else {
            return [:]
        }
        return decoded
    }

    /// The baby's birth date, or `nil` if not yet configured.
    static var birthDate: Date? {
        get {
            let defaults = userDefaults
            guard defaults.object(forKey: birthDateKey) != nil else { return nil }
            let timestamp = defaults.double(forKey: birthDateKey)
            return timestamp > 0 ? Date(timeIntervalSince1970: timestamp) : nil
        }
        set {
            let defaults = userDefaults
            if let newValue {
                defaults.set(newValue.timeIntervalSince1970, forKey: birthDateKey)
            } else {
                defaults.removeObject(forKey: birthDateKey)
            }
        }
    }

    /// Approximate age in months (30.4375 days per month) clamped to `>= 0`.
    static func ageInMonths(
        from birthDate: Date,
        at referenceDate: Date = .now
    ) -> Double {
        let days = max(0, referenceDate.timeIntervalSince(birthDate) / 86_400)
        return days / 30.4375
    }

    /// Human-readable age string such as `"12 days"`, `"6 weeks"`, `"4 months"`, or `"1 yr 3 mo"`.
    static func ageDisplayString(
        from birthDate: Date,
        at referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> String {
        let start = calendar.startOfDay(for: birthDate)
        let end = calendar.startOfDay(for: referenceDate)
        guard end >= start else { return String(localized: "\(0) days") }

        let components = calendar.dateComponents([.year, .month], from: start, to: end)
        let years = components.year ?? 0
        let months = components.month ?? 0

        if years >= 1 {
            if months > 0 {
                return String(localized: "\(years) yr \(months) mo")
            }
            return String(localized: "\(years) years")
        }

        if months >= 2 {
            return String(localized: "\(months) months")
        }

        let totalDays = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        if totalDays >= 14 {
            let weeks = totalDays / 7
            return String(localized: "\(weeks) weeks")
        }

        return String(localized: "\(totalDays) days")
    }
}
