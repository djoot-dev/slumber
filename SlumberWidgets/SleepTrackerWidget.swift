import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Timeline Entry

struct SleepTrackerEntry: TimelineEntry {
    let date: Date
    let activeSleepStart: Date?
    let lastSleepEnd: Date?

    var isSleeping: Bool {
        activeSleepStart != nil
    }
}

// MARK: - Timeline Provider

struct SleepTrackerProvider: TimelineProvider {
    func placeholder(in context: Context) -> SleepTrackerEntry {
        SleepTrackerEntry(
            date: .now,
            activeSleepStart: nil,
            lastSleepEnd: .now.addingTimeInterval(-80 * 60)
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SleepTrackerEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }

        Task { @MainActor in
            let entry = await fetchCurrentEntry(at: .now)
            completion(entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SleepTrackerEntry>) -> Void) {
        Task { @MainActor in
            let now = Date()
            let current = await fetchCurrentEntry(at: now)

            if current.isSleeping {
                // Text(..., style: .timer) ticks live on its own; reload is triggered by ToggleSleepIntent.
                let timeline = Timeline(entries: [current], policy: .never)
                completion(timeline)
                return
            }

            guard let lastSleepEnd = current.lastSleepEnd else {
                let timeline = Timeline(entries: [current], policy: .never)
                completion(timeline)
                return
            }

            // Generate minute-by-minute entries for the next hour so "Awake for Xh Ym" stays current.
            let entries: [SleepTrackerEntry] = (0..<60).compactMap { minuteOffset in
                guard let entryDate = Calendar.current.date(byAdding: .minute, value: minuteOffset, to: now) else {
                    return nil
                }
                return SleepTrackerEntry(
                    date: entryDate,
                    activeSleepStart: nil,
                    lastSleepEnd: lastSleepEnd
                )
            }

            let timeline = Timeline(entries: entries, policy: .atEnd)
            completion(timeline)
        }
    }

    @MainActor
    private func fetchCurrentEntry(at date: Date) async -> SleepTrackerEntry {
        do {
            if let activeSleep = try await TrackingManager.shared.fetchActiveEvent(type: .sleep) {
                return SleepTrackerEntry(
                    date: date,
                    activeSleepStart: activeSleep.startTime,
                    lastSleepEnd: nil
                )
            }

            let recentEvents = try await TrackingManager.shared.fetchRecentEvents(limit: 20)
            let lastSleepEnd = recentEvents.first { $0.type == .sleep && $0.endTime != nil }?.endTime
            return SleepTrackerEntry(
                date: date,
                activeSleepStart: nil,
                lastSleepEnd: lastSleepEnd
            )
        } catch {
            return SleepTrackerEntry(
                date: date,
                activeSleepStart: nil,
                lastSleepEnd: nil
            )
        }
    }
}

// MARK: - Theme

private enum SleepWidgetTheme {
    static let backgroundTop = Color(red: 0.05, green: 0.05, blue: 0.07)
    static let backgroundBottom = Color(red: 0.09, green: 0.07, blue: 0.10)
    static let amber = Color(red: 0.95, green: 0.67, blue: 0.28)
    static let softCream = Color(red: 0.95, green: 0.91, blue: 0.84)
    static let mutedText = Color(red: 0.62, green: 0.58, blue: 0.54)
    static let surfaceFill = Color(red: 0.95, green: 0.67, blue: 0.28).opacity(0.14)
    static let surfaceBorder = Color(red: 0.95, green: 0.67, blue: 0.28).opacity(0.32)
}

// MARK: - Views

struct SleepTrackerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SleepTrackerEntry

    var body: some View {
        switch family {
        case .systemSmall:
            smallView
        case .systemMedium:
            mediumView
        case .accessoryRectangular:
            accessoryRectangularView
        default:
            smallView
        }
    }

    // MARK: Small

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 8) {
            statusHeader

            Spacer(minLength: 0)

            if let startTime = entry.activeSleepStart {
                Text(startTime, style: .timer)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(SleepWidgetTheme.amber)
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
            } else {
                Text(awakeSummaryText)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(SleepWidgetTheme.softCream)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 0)

            toggleButton(compact: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(2)
    }

    // MARK: Medium

    private var mediumView: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                statusHeader

                Spacer(minLength: 0)

                if let startTime = entry.activeSleepStart {
                    Text(startTime, style: .timer)
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SleepWidgetTheme.amber)
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)

                    Text("Started \(startTime.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(SleepWidgetTheme.mutedText)
                } else {
                    Text(awakeSummaryText)
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .foregroundStyle(SleepWidgetTheme.softCream)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)

                    if let lastEnd = entry.lastSleepEnd {
                        Text("Ended \(lastEnd.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(SleepWidgetTheme.mutedText)
                    } else {
                        Text("Tap to begin tracking")
                            .font(.caption)
                            .foregroundStyle(SleepWidgetTheme.mutedText)
                    }
                }

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            toggleButton(compact: false)
                .frame(width: 124)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(2)
    }

    // MARK: Lock Screen (.accessoryRectangular)

    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: entry.isSleeping ? "moon.zzz.fill" : "sun.horizon.fill")
                    .font(.caption2)
                if let startTime = entry.activeSleepStart {
                    Text(startTime, style: .timer)
                        .font(.headline.monospacedDigit())
                } else {
                    Text(awakeSummaryText)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }

            Button(intent: ToggleSleepIntent()) {
                Label(buttonTitle, systemImage: buttonSymbol)
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Shared Subviews

    private var statusHeader: some View {
        HStack(spacing: 6) {
            Image(systemName: entry.isSleeping ? "moon.zzz.fill" : "sun.horizon.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(SleepWidgetTheme.amber)

            Text(entry.isSleeping ? "Sleeping" : "Awake")
                .font(.caption.weight(.semibold))
                .foregroundStyle(SleepWidgetTheme.amber.opacity(0.9))
                .textCase(.uppercase)
                .tracking(0.6)
        }
    }

    private func toggleButton(compact: Bool) -> some View {
        Button(intent: ToggleSleepIntent()) {
            HStack(spacing: 6) {
                Image(systemName: buttonSymbol)
                    .font(.caption.weight(.semibold))
                Text(buttonTitle)
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(entry.isSleeping ? SleepWidgetTheme.softCream : SleepWidgetTheme.amber)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 6 : 9)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SleepWidgetTheme.surfaceFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(SleepWidgetTheme.surfaceBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var buttonTitle: String {
        entry.isSleeping ? "Wake Up" : "Start Sleep"
    }

    private var buttonSymbol: String {
        entry.isSleeping ? "sunrise.fill" : "moon.fill"
    }

    private var awakeSummaryText: String {
        guard let lastSleepEnd = entry.lastSleepEnd else {
            return "Ready to sleep"
        }
        return Self.formatAwakeDuration(since: lastSleepEnd, at: entry.date)
    }

    static func formatAwakeDuration(since endDate: Date, at currentDate: Date) -> String {
        let totalMinutes = max(0, Int(currentDate.timeIntervalSince(endDate) / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours > 0 && minutes > 0 {
            return "Awake for \(hours)h \(minutes)m"
        } else if hours > 0 {
            return "Awake for \(hours)h"
        } else {
            return "Awake for \(minutes)m"
        }
    }
}

// MARK: - Widget Definition

struct SleepTrackerWidget: Widget {
    let kind: String = "SleepTrackerWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SleepTrackerProvider()) { entry in
            SleepTrackerWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [
                            SleepWidgetTheme.backgroundTop,
                            SleepWidgetTheme.backgroundBottom
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
        }
        .configurationDisplayName("Sleep Tracker")
        .description("Track baby sleep sessions directly from your Home Screen or Lock Screen.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

// MARK: - Previews

#Preview("Sleeping - Small", as: .systemSmall) {
    SleepTrackerWidget()
} timeline: {
    SleepTrackerEntry(
        date: .now,
        activeSleepStart: .now.addingTimeInterval(-35 * 60),
        lastSleepEnd: nil
    )
}

#Preview("Awake - Medium", as: .systemMedium) {
    SleepTrackerWidget()
} timeline: {
    SleepTrackerEntry(
        date: .now,
        activeSleepStart: nil,
        lastSleepEnd: .now.addingTimeInterval(-80 * 60)
    )
}

#Preview("Awake - Lock Screen", as: .accessoryRectangular) {
    SleepTrackerWidget()
} timeline: {
    SleepTrackerEntry(
        date: .now,
        activeSleepStart: nil,
        lastSleepEnd: .now.addingTimeInterval(-80 * 60)
    )
}
