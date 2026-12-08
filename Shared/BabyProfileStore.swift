import Foundation

/// Stores and formats the baby's profile (currently birth date) in the shared App Group container
/// so both the main app and `SlumberWidgets` can use age-aware sleep predictions.
enum BabyProfileStore {
    static let birthDateKey = "babyBirthDateTimestamp"
    static let volumeUnitKey = "slumberVolumeUnit"
    static let lastPumpLeftMlKey = "slumberLastPumpLeftMl"
    static let lastPumpRightMlKey = "slumberLastPumpRightMl"
    static let lastBottleMlKey = "slumberLastBottleMl"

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
        guard end >= start else { return "0 days" }

        let components = calendar.dateComponents([.year, .month], from: start, to: end)
        let years = components.year ?? 0
        let months = components.month ?? 0

        if years >= 1 {
            if months > 0 {
                return "\(years) yr \(months) mo"
            }
            return years == 1 ? "1 year" : "\(years) years"
        }

        if months >= 2 {
            return "\(months) months"
        }

        let totalDays = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        if totalDays >= 14 {
            let weeks = totalDays / 7
            return weeks == 1 ? "1 week" : "\(weeks) weeks"
        }

        return totalDays == 1 ? "1 day" : "\(totalDays) days"
    }
}
