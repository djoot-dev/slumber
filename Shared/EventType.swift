import Foundation

/// Represents the category of a tracked baby event.
///
/// Backed by `String` and conforming to `Codable` for SwiftData persistence.
enum EventType: String, Codable, CaseIterable, Identifiable, Sendable {
    case sleep
    case diaper
    case pump
    case nursing
    case bottle

    var id: String { rawValue }
}

/// Side classification for an instant nursing log.
enum NursingSide: String, CaseIterable, Codable, Identifiable, Sendable {
    case left
    case right
    case both

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .left: String(localized: "L", comment: "Short label for left nursing side")
        case .right: String(localized: "R", comment: "Short label for right nursing side")
        case .both: String(localized: "Both", comment: "Label for both nursing sides")
        }
    }

    var displayLabel: String {
        switch self {
        case .left: String(localized: "Left")
        case .right: String(localized: "Right")
        case .both: String(localized: "Both")
        }
    }

    var historyTitle: String {
        switch self {
        case .left: String(localized: "Nursing · Left")
        case .right: String(localized: "Nursing · Right")
        case .both: String(localized: "Nursing · Both")
        }
    }
}

/// Classification for a logged diaper change.
enum DiaperKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case wet
    case dirty
    case both

    var id: String { rawValue }

    var label: String {
        switch self {
        case .wet: String(localized: "Wet")
        case .dirty: String(localized: "Dirty")
        case .both: String(localized: "Both")
        }
    }

    var historyTitle: String {
        switch self {
        case .wet: String(localized: "Wet Diaper")
        case .dirty: String(localized: "Dirty Diaper")
        case .both: String(localized: "Wet & Dirty")
        }
    }
}

/// Preferred display unit for pumping volumes. Volumes are always stored canonically in milliliters.
enum VolumeUnit: String, CaseIterable, Codable, Identifiable, Sendable {
    case ml
    case oz

    var id: String { rawValue }

    var label: String { rawValue }

    static let maxPerSideMl: Int = 200
    static let maxBottleMl: Int = 240
    private static let mlPerOz: Double = 29.5735

    static var defaultForLocale: VolumeUnit {
        Locale.current.measurementSystem == .metric ? .ml : .oz
    }

    /// Snaps a raw milliliter value to clean increments (`5 ml` or `0.5 oz`) within `0...maxMl`.
    func snap(rawMl: Double, maxMl: Int = VolumeUnit.maxPerSideMl) -> Int {
        let clamped = max(0, min(Double(maxMl), rawMl))
        switch self {
        case .ml:
            return Int((clamped / 5.0).rounded()) * 5
        case .oz:
            let halfOzSteps = (clamped / Self.mlPerOz * 2.0).rounded()
            let snapped = Int((halfOzSteps / 2.0 * Self.mlPerOz).rounded())
            return max(0, min(maxMl, snapped))
        }
    }

    /// Formats a milliliter value with unit (e.g. `"60 ml"` or `"2.5 oz"`).
    func format(ml: Int) -> String {
        "\(formatValue(ml: ml)) \(label)"
    }

    /// Converts a milliliter quantity to a numeric value in this unit for chart axes.
    func chartValue(fromMl ml: Double) -> Double {
        let clamped = max(0, ml)
        switch self {
        case .ml:
            return clamped
        case .oz:
            return clamped / Self.mlPerOz
        }
    }

    /// Formats a milliliter value without unit (e.g. `"60"` or `"2.5"`).
    func formatValue(ml: Int) -> String {
        let clamped = max(0, ml)
        switch self {
        case .ml:
            return "\(clamped)"
        case .oz:
            let oz = (Double(clamped) / Self.mlPerOz * 2.0).rounded() / 2.0
            if oz.truncatingRemainder(dividingBy: 1) == 0 {
                return "\(Int(oz))"
            }
            return String(format: "%.1f", oz)
        }
    }
}
