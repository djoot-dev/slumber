import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Timeline Entry

struct BabySleepSnapshot: Identifiable, Sendable {
    let id: UUID
    let name: String
    let hasCustomName: Bool
    let colorToken: String
    let activeSleepStart: Date?
    let effectiveTimerStartDate: Date?
    let isPaused: Bool
    let pausedElapsedSeconds: Int?
    let lastSleepEnd: Date?

    var isSleeping: Bool {
        activeSleepStart != nil
    }

    var accentColor: BabyColor {
        BabyColor.from(token: colorToken)
    }
}

struct SleepTrackerEntry: TimelineEntry {
    let date: Date
    let babies: [BabySleepSnapshot]
    let isPinnedToSingleBaby: Bool

    var primarySnapshot: BabySleepSnapshot {
        babies.first ?? BabySleepSnapshot(
            id: UUID(),
            name: "Baby",
            hasCustomName: false,
            colorToken: BabyColor.amber.rawValue,
            activeSleepStart: nil,
            effectiveTimerStartDate: nil,
            isPaused: false,
            pausedElapsedSeconds: nil,
            lastSleepEnd: nil
        )
    }

    var hasAnyAwakeWithLastEnd: Bool {
        babies.contains { !$0.isSleeping && $0.lastSleepEnd != nil }
    }
}

// MARK: - Timeline Provider

struct SleepTrackerProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SleepTrackerEntry {
        SleepTrackerEntry(
            date: .now,
            babies: [
                BabySleepSnapshot(
                    id: UUID(),
                    name: "Baby",
                    hasCustomName: false,
                    colorToken: BabyColor.amber.rawValue,
                    activeSleepStart: nil,
                    effectiveTimerStartDate: nil,
                    isPaused: false,
                    pausedElapsedSeconds: nil,
                    lastSleepEnd: .now.addingTimeInterval(-80 * 60)
                )
            ],
            isPinnedToSingleBaby: false
        )
    }

    func snapshot(for configuration: SelectBabyWidgetIntent, in context: Context) async -> SleepTrackerEntry {
        if context.isPreview {
            return placeholder(in: context)
        }
        return await fetchEntry(for: configuration, at: .now)
    }

    func timeline(for configuration: SelectBabyWidgetIntent, in context: Context) async -> Timeline<SleepTrackerEntry> {
        let now = Date()
        let current = await fetchEntry(for: configuration, at: now)

        guard current.hasAnyAwakeWithLastEnd else {
            // Active timers tick live via Text(..., style: .timer); reload is triggered by intents.
            return Timeline(entries: [current], policy: .never)
        }

        // Generate minute-by-minute entries for the next hour so "Awake for Xh Ym" stays current.
        let entries: [SleepTrackerEntry] = (0..<60).compactMap { minuteOffset in
            guard let entryDate = Calendar.current.date(byAdding: .minute, value: minuteOffset, to: now) else {
                return nil
            }
            return SleepTrackerEntry(
                date: entryDate,
                babies: current.babies,
                isPinnedToSingleBaby: current.isPinnedToSingleBaby
            )
        }

        return Timeline(entries: entries, policy: .atEnd)
    }

    @MainActor
    private func fetchEntry(for configuration: SelectBabyWidgetIntent, at date: Date) async -> SleepTrackerEntry {
        do {
            let allBabies = try TrackingManager.shared.fetchBabies()
            let targetBabies: [Baby]
            let isPinned: Bool

            if let pinned = configuration.baby,
               let match = allBabies.first(where: { $0.id == pinned.id }) {
                targetBabies = [match]
                isPinned = true
            } else {
                targetBabies = allBabies
                isPinned = false
            }

            var snapshots: [BabySleepSnapshot] = []
            for baby in targetBabies {
                let fallbackIndex = allBabies.firstIndex(where: { $0.id == baby.id }) ?? 0
                let activeSleep = try await TrackingManager.shared.fetchActiveEvent(type: .sleep, for: baby.id)
                let pausedSeconds: Int? = if let activeSleep, activeSleep.isPaused {
                    Int(activeSleep.duration(at: activeSleep.pausedAt ?? date))
                } else {
                    nil
                }

                let lastSleepEnd: Date?
                if activeSleep == nil {
                    let recent = try await TrackingManager.shared.fetchRecentEvents(limit: 20, for: baby.id)
                    lastSleepEnd = recent.first { $0.type == .sleep && $0.endTime != nil }?.endTime
                } else {
                    lastSleepEnd = nil
                }

                snapshots.append(
                    BabySleepSnapshot(
                        id: baby.id,
                        name: baby.displayName(fallbackIndex: fallbackIndex),
                        hasCustomName: baby.hasName,
                        colorToken: baby.colorToken,
                        activeSleepStart: activeSleep?.startTime,
                        effectiveTimerStartDate: activeSleep?.effectiveTimerStartDate,
                        isPaused: activeSleep?.isPaused ?? false,
                        pausedElapsedSeconds: pausedSeconds,
                        lastSleepEnd: lastSleepEnd
                    )
                )
            }

            return SleepTrackerEntry(
                date: date,
                babies: snapshots,
                isPinnedToSingleBaby: isPinned
            )
        } catch {
            return SleepTrackerEntry(
                date: date,
                babies: [],
                isPinnedToSingleBaby: false
            )
        }
    }
}

// MARK: - Theme

private enum SleepWidgetTheme {
    static let backgroundTop = Color(red: 0.05, green: 0.05, blue: 0.07)
    static let backgroundBottom = Color(red: 0.09, green: 0.07, blue: 0.10)
    static let softCream = Color(red: 0.95, green: 0.91, blue: 0.84)
    static let mutedText = Color(red: 0.62, green: 0.58, blue: 0.54)
}

// MARK: - Views

struct SleepTrackerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SleepTrackerEntry

    private var focusedSnapshot: BabySleepSnapshot {
        if entry.isPinnedToSingleBaby || entry.babies.count <= 1 {
            return entry.primarySnapshot
        }
        return entry.babies.first(where: { $0.isSleeping }) ?? entry.primarySnapshot
    }

    var body: some View {
        switch family {
        case .systemSmall:
            smallView(for: focusedSnapshot)
        case .systemMedium:
            if !entry.isPinnedToSingleBaby && entry.babies.count > 1 {
                multiBabyMediumView(snapshots: Array(entry.babies.prefix(2)))
            } else {
                singleBabyMediumView(for: entry.primarySnapshot)
            }
        case .accessoryRectangular:
            accessoryRectangularView(for: focusedSnapshot)
        default:
            smallView(for: focusedSnapshot)
        }
    }

    // MARK: Small

    private func smallView(for snapshot: BabySleepSnapshot) -> some View {
        let accent = snapshot.accentColor
        return VStack(alignment: .leading, spacing: 8) {
            statusHeader(for: snapshot, showName: snapshot.hasCustomName || entry.babies.count > 1)

            Spacer(minLength: 0)

            if snapshot.isSleeping {
                sleepTimerText(for: snapshot)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        snapshot.isPaused
                            ? accent.color.opacity(0.7)
                            : accent.color
                    )
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
            } else {
                Text(awakeSummaryText(for: snapshot))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(SleepWidgetTheme.softCream)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 0)

            if snapshot.isSleeping {
                HStack(spacing: 6) {
                    pauseResumeIconButton(for: snapshot)
                    toggleButton(for: snapshot, compact: false)
                }
            } else {
                toggleButton(for: snapshot, compact: false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(2)
    }

    // MARK: Medium (Single Baby)

    private func singleBabyMediumView(for snapshot: BabySleepSnapshot) -> some View {
        let accent = snapshot.accentColor
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                statusHeader(for: snapshot, showName: snapshot.hasCustomName || entry.babies.count > 1)

                Spacer(minLength: 0)

                if let startTime = snapshot.activeSleepStart {
                    sleepTimerText(for: snapshot)
                        .font(.system(size: 32, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(
                            snapshot.isPaused
                                ? accent.color.opacity(0.7)
                                : accent.color
                        )
                        .minimumScaleFactor(0.75)
                        .lineLimit(1)

                    Text("Started \(startTime.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(SleepWidgetTheme.mutedText)
                } else {
                    Text(awakeSummaryText(for: snapshot))
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .foregroundStyle(SleepWidgetTheme.softCream)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)

                    if let lastEnd = snapshot.lastSleepEnd {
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

            if snapshot.isSleeping {
                VStack(spacing: 8) {
                    pauseResumeButton(for: snapshot)
                    toggleButton(for: snapshot, compact: false)
                }
                .frame(width: 124)
            } else {
                toggleButton(for: snapshot, compact: false)
                    .frame(width: 124)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(2)
    }

    // MARK: Medium (Multi-Baby Side-by-Side)

    private func multiBabyMediumView(snapshots: [BabySleepSnapshot]) -> some View {
        HStack(spacing: 10) {
            ForEach(snapshots) { snapshot in
                let accent = snapshot.accentColor
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(accent.color)
                            .frame(width: 7, height: 7)

                        Text(snapshot.name)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(SleepWidgetTheme.softCream)
                            .lineLimit(1)

                        Spacer(minLength: 0)

                        Image(systemName: statusSymbol(for: snapshot))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(accent.color)
                    }

                    Spacer(minLength: 0)

                    if snapshot.isSleeping {
                        sleepTimerText(for: snapshot)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(snapshot.isPaused ? accent.color.opacity(0.7) : accent.color)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                    } else {
                        Text(awakeSummaryText(for: snapshot))
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(SleepWidgetTheme.softCream)
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }

                    Spacer(minLength: 0)

                    toggleButton(for: snapshot, compact: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.05))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            snapshot.isSleeping ? accent.border : Color.white.opacity(0.08),
                            lineWidth: 1
                        )
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Lock Screen (.accessoryRectangular)

    private func accessoryRectangularView(for snapshot: BabySleepSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: statusSymbol(for: snapshot))
                    .font(.caption2)

                if snapshot.hasCustomName || entry.babies.count > 1 {
                    Text(snapshot.name)
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                }

                if snapshot.isSleeping {
                    sleepTimerText(for: snapshot)
                        .font(.headline.monospacedDigit())
                } else {
                    Text(awakeSummaryText(for: snapshot))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }

            Button(intent: ToggleSleepIntent(
                babyID: snapshot.id,
                babyName: snapshot.name,
                colorToken: snapshot.colorToken
            )) {
                Label(buttonTitle(for: snapshot), systemImage: buttonSymbol(for: snapshot))
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Shared Subviews

    @ViewBuilder
    private func sleepTimerText(for snapshot: BabySleepSnapshot) -> some View {
        if snapshot.isPaused, let seconds = snapshot.pausedElapsedSeconds {
            Text(Self.formatTimer(seconds: seconds))
        } else if let timerStart = snapshot.effectiveTimerStartDate ?? snapshot.activeSleepStart {
            Text(timerStart, style: .timer)
        }
    }

    private func statusSymbol(for snapshot: BabySleepSnapshot) -> String {
        guard snapshot.isSleeping else { return "sun.horizon.fill" }
        return snapshot.isPaused ? "pause.circle.fill" : "moon.zzz.fill"
    }

    private func statusTitle(for snapshot: BabySleepSnapshot, showName: Bool) -> String {
        let state = snapshot.isSleeping ? (snapshot.isPaused ? "Paused" : "Sleeping") : "Awake"
        if showName {
            return "\(snapshot.name) · \(state)"
        }
        return state
    }

    private func statusHeader(for snapshot: BabySleepSnapshot, showName: Bool) -> some View {
        let accent = snapshot.accentColor
        return HStack(spacing: 6) {
            Image(systemName: statusSymbol(for: snapshot))
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent.color)

            Text(statusTitle(for: snapshot, showName: showName))
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent.color.opacity(0.9))
                .textCase(.uppercase)
                .tracking(0.5)
                .lineLimit(1)
        }
    }

    private func pauseResumeButton(for snapshot: BabySleepSnapshot) -> some View {
        let accent = snapshot.accentColor
        return Button(intent: TogglePauseSleepIntent(
            babyID: snapshot.id,
            babyName: snapshot.name,
            colorToken: snapshot.colorToken
        )) {
            HStack(spacing: 6) {
                Image(systemName: snapshot.isPaused ? "play.fill" : "pause.fill")
                    .font(.caption.weight(.semibold))
                Text(snapshot.isPaused ? "Resume" : "Pause")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(accent.color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(accent.tint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(accent.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func pauseResumeIconButton(for snapshot: BabySleepSnapshot) -> some View {
        let accent = snapshot.accentColor
        return Button(intent: TogglePauseSleepIntent(
            babyID: snapshot.id,
            babyName: snapshot.name,
            colorToken: snapshot.colorToken
        )) {
            Image(systemName: snapshot.isPaused ? "play.fill" : "pause.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(accent.color)
                .frame(width: 36)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(accent.tint)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(accent.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func toggleButton(for snapshot: BabySleepSnapshot, compact: Bool) -> some View {
        let accent = snapshot.accentColor
        return Button(intent: ToggleSleepIntent(
            babyID: snapshot.id,
            babyName: snapshot.name,
            colorToken: snapshot.colorToken
        )) {
            HStack(spacing: 5) {
                Image(systemName: buttonSymbol(for: snapshot))
                    .font(.caption.weight(.semibold))
                Text(compact ? (snapshot.isSleeping ? "Wake" : "Sleep") : buttonTitle(for: snapshot))
                    .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
            }
            .foregroundStyle(snapshot.isSleeping ? SleepWidgetTheme.softCream : accent.color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 7 : 9)
            .padding(.horizontal, compact ? 8 : 10)
            .background(
                RoundedRectangle(cornerRadius: compact ? 10 : 12, style: .continuous)
                    .fill(accent.tint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 10 : 12, style: .continuous)
                    .strokeBorder(accent.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func buttonTitle(for snapshot: BabySleepSnapshot) -> String {
        snapshot.isSleeping ? "Wake Up" : "Start Sleep"
    }

    private func buttonSymbol(for snapshot: BabySleepSnapshot) -> String {
        snapshot.isSleeping ? "sunrise.fill" : "moon.fill"
    }

    private func awakeSummaryText(for snapshot: BabySleepSnapshot) -> String {
        guard let lastSleepEnd = snapshot.lastSleepEnd else {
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

    static func formatTimer(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let remainingSeconds = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainingSeconds)
        }
        return String(format: "%02d:%02d", minutes, remainingSeconds)
    }
}

// MARK: - Widget Definition

struct SleepTrackerWidget: Widget {
    let kind: String = "SleepTrackerWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectBabyWidgetIntent.self,
            provider: SleepTrackerProvider()
        ) { entry in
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
        babies: [
            BabySleepSnapshot(
                id: UUID(),
                name: "Maya",
                hasCustomName: true,
                colorToken: BabyColor.amber.rawValue,
                activeSleepStart: .now.addingTimeInterval(-35 * 60),
                effectiveTimerStartDate: .now.addingTimeInterval(-35 * 60),
                isPaused: false,
                pausedElapsedSeconds: nil,
                lastSleepEnd: nil
            )
        ],
        isPinnedToSingleBaby: false
    )
}

#Preview("Two Babies - Medium", as: .systemMedium) {
    SleepTrackerWidget()
} timeline: {
    SleepTrackerEntry(
        date: .now,
        babies: [
            BabySleepSnapshot(
                id: UUID(),
                name: "Maya",
                hasCustomName: true,
                colorToken: BabyColor.amber.rawValue,
                activeSleepStart: .now.addingTimeInterval(-35 * 60),
                effectiveTimerStartDate: .now.addingTimeInterval(-35 * 60),
                isPaused: false,
                pausedElapsedSeconds: nil,
                lastSleepEnd: nil
            ),
            BabySleepSnapshot(
                id: UUID(),
                name: "Leo",
                hasCustomName: true,
                colorToken: BabyColor.sky.rawValue,
                activeSleepStart: nil,
                effectiveTimerStartDate: nil,
                isPaused: false,
                pausedElapsedSeconds: nil,
                lastSleepEnd: .now.addingTimeInterval(-80 * 60)
            )
        ],
        isPinnedToSingleBaby: false
    )
}
