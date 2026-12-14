import SwiftUI

/// Night-friendly, OLED-first design tokens for Slumber.
/// Uses pure black backgrounds and warm amber accents to minimize blue light in dark nurseries.
enum SlumberTheme {
    /// Pure black (`#000000`) for OLED power savings and minimal ambient light.
    static let background = Color(hex: 0x000000)

    /// Elevated dark gray (`#121212`) for cards and sheets.
    static let cardBackground = Color(hex: 0x121212)

    /// Slightly lighter surface (`#1C1C1E`) for interactive pills and nested controls.
    static let elevatedControl = Color(hex: 0x1C1C1E)

    /// Warm amber (`#F59E0B`) primary accent.
    static let amber = Color(hex: 0xF59E0B)

    /// Soft amber tint for subtle pill/card backgrounds.
    static let amberTint = Color(hex: 0xF59E0B).opacity(0.14)

    /// Soft amber border for highlighted surfaces.
    static let amberBorder = Color(hex: 0xF59E0B).opacity(0.32)

    /// Warm off-white for primary text to avoid harsh blue-white glare.
    static let textPrimary = Color(hex: 0xF5EFE6)

    /// Muted warm gray for secondary labels and timestamps.
    static let textSecondary = Color(hex: 0x9CA3AF)

    /// Subtle hairline border for `#121212` cards.
    static let cardBorder = Color.white.opacity(0.08)

    /// Muted warm red for destructive actions.
    static let destructive = Color(hex: 0xEF4444)

    /// Soft destructive tint for delete button background.
    static let destructiveTint = Color(hex: 0xEF4444).opacity(0.14)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

/// Shared duration and date formatting helpers for the sleep tracker UI.
enum SleepFormatting {
    /// Formats a duration in seconds as `Xh Ym`, `Xh`, or `Ym`.
    static func formatDuration(_ interval: TimeInterval) -> String {
        let totalMinutes = max(0, Int(interval / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours > 0 && minutes > 0 {
            return String(localized: "\(hours)h \(minutes)m")
        } else if hours > 0 {
            return String(localized: "\(hours)h")
        } else {
            return String(localized: "\(minutes)m")
        }
    }

    /// Formats an active sleep timer as `HH:MM:SS` or `MM:SS`.
    static func formatLiveTimer(from startTime: Date, to currentDate: Date) -> String {
        formatLiveTimer(duration: currentDate.timeIntervalSince(startTime))
    }

    /// Formats a duration in seconds as `H:MM:SS` or `MM:SS`.
    static func formatLiveTimer(duration: TimeInterval) -> String {
        let totalSeconds = max(0, Int(duration))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        } else {
            return String(format: "%02d:%02d", minutes, seconds)
        }
    }

    /// Formats a date into a short relative day label (`Today`, `Yesterday`, or `MMM d`).
    static func relativeDayLabel(for date: Date, relativeTo referenceDate: Date = .now) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: referenceDate) {
            return String(localized: "Today")
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: referenceDate),
                  calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "Yesterday")
        } else {
            return date.formatted(.dateTime.month(.abbreviated).day())
        }
    }

    /// Formats a past timestamp as a natural relative phrase (e.g. `17 hours ago`, `yesterday`, `5 days ago`).
    static func relativeTimePhrase(for date: Date, relativeTo referenceDate: Date = .now) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: date, relativeTo: referenceDate)
    }
}
