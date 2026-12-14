import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Timeline Entry

struct SleepTrackerEntry: TimelineEntry {
    let date: Date
    let babies: [BabySleepSnapshot]
    let isPinnedToSingleBaby: Bool

    var primarySnapshot: BabySleepSnapshot {
        babies.first ?? BabySleepSnapshot(
            id: UUID(),
            name: String(localized: "Baby"),
            hasCustomName: false,
            colorToken: BabyColor.amber.rawValue,
            activeSleepStart: nil,
            effectiveTimerStartDate: nil,
            isPaused: false,
            pausedElapsedSeconds: nil,
            lastSleepEnd: nil
        )
    }

    var needsMinuteRefresh: Bool {
        babies.contains { $0.needsMinuteRefresh }
    }
}

// MARK: - Timeline Provider

struct SleepTrackerProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SleepTrackerEntry {
        SleepTrackerEntry(
            date: .now,
            babies: [BabySleepSnapshot.placeholder(name: "Maya", isSleeping: false, withQuickTrackers: true)],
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
        let clearedBabies = current.babies.map { $0.clearingFeedback() }
        let hasFeedback = current.babies.contains { $0.recentFeedback != nil }

        var entries: [SleepTrackerEntry] = [current]
        if hasFeedback {
            entries.append(
                SleepTrackerEntry(
                    date: now.addingTimeInterval(WidgetTimelineSchedule.feedbackClearDelay),
                    babies: clearedBabies,
                    isPinnedToSingleBaby: current.isPinnedToSingleBaby
                )
            )
        }

        guard current.needsMinuteRefresh else {
            // Active timers tick live via Text(..., style: .timer); reload is triggered by intents.
            return Timeline(entries: entries, policy: .never)
        }

        // Keep relative durations fresh with a compact set of entries to stay well within WidgetKit's memory & archive limits.
        for minuteOffset in WidgetTimelineSchedule.refreshMinuteOffsets {
            if let entryDate = Calendar.current.date(byAdding: .minute, value: minuteOffset, to: now) {
                entries.append(
                    SleepTrackerEntry(
                        date: entryDate,
                        babies: clearedBabies,
                        isPinnedToSingleBaby: current.isPinnedToSingleBaby
                    )
                )
            }
        }

        return Timeline(entries: entries, policy: .atEnd)
    }

    @MainActor
    private func fetchEntry(for configuration: SelectBabyWidgetIntent, at date: Date) async -> SleepTrackerEntry {
        let result = await WidgetSnapshotLoader.load(for: configuration, at: date)
        return SleepTrackerEntry(
            date: date,
            babies: result.babies,
            isPinnedToSingleBaby: result.isPinned
        )
    }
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
        case .systemLarge:
            if !entry.isPinnedToSingleBaby && entry.babies.count > 1 {
                multiBabyLargeView(snapshots: Array(entry.babies.prefix(2)))
            } else {
                singleBabyLargeView(for: entry.primarySnapshot)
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
                    .foregroundStyle(SlumberWidgetTheme.softCream)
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
                        .foregroundStyle(SlumberWidgetTheme.mutedText)
                } else {
                    Text(awakeSummaryText(for: snapshot))
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                        .foregroundStyle(SlumberWidgetTheme.softCream)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)

                    if let lastEnd = snapshot.lastSleepEnd {
                        if SleepPredictionEngine.isAwakeDurationStale(since: lastEnd, at: entry.date) {
                            Text("Last sleep \(Self.formatRelativeLastSleep(lastEnd, at: entry.date))")
                                .font(.caption)
                                .foregroundStyle(SlumberWidgetTheme.mutedText)
                        } else {
                            Text("Ended \(lastEnd.formatted(date: .omitted, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(SlumberWidgetTheme.mutedText)
                        }
                    } else {
                        Text("Tap to begin tracking")
                            .font(.caption)
                            .foregroundStyle(SlumberWidgetTheme.mutedText)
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
                            .foregroundStyle(SlumberWidgetTheme.softCream)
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
                            .foregroundStyle(SlumberWidgetTheme.softCream)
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

    // MARK: Large (Single Baby — Sleep + Quick Trackers + Today's Summary)

    private func singleBabyLargeView(for snapshot: BabySleepSnapshot) -> some View {
        let accent = snapshot.accentColor
        let isCompactTrackers = snapshot.enabledQuickTrackerCount >= 3

        return VStack(alignment: .leading, spacing: isCompactTrackers ? 10 : 12) {
            // Top Sleep Hero
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    statusHeader(for: snapshot, showName: snapshot.hasCustomName || entry.babies.count > 1)

                    if let startTime = snapshot.activeSleepStart {
                        sleepTimerText(for: snapshot)
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(snapshot.isPaused ? accent.color.opacity(0.7) : accent.color)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)

                        Text("Started \(startTime.formatted(date: .omitted, time: .shortened))")
                            .font(.caption2)
                            .foregroundStyle(SlumberWidgetTheme.mutedText)
                    } else {
                        Text(awakeSummaryText(for: snapshot))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(SlumberWidgetTheme.softCream)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        if let lastEnd = snapshot.lastSleepEnd {
                            if SleepPredictionEngine.isAwakeDurationStale(since: lastEnd, at: entry.date) {
                                Text("Last sleep \(Self.formatRelativeLastSleep(lastEnd, at: entry.date))")
                                    .font(.caption2)
                                    .foregroundStyle(SlumberWidgetTheme.mutedText)
                            } else {
                                Text("Woke at \(lastEnd.formatted(date: .omitted, time: .shortened))")
                                    .font(.caption2)
                                    .foregroundStyle(SlumberWidgetTheme.mutedText)
                            }
                        } else {
                            Text("Tap to begin tracking")
                                .font(.caption2)
                                .foregroundStyle(SlumberWidgetTheme.mutedText)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if snapshot.isSleeping {
                    VStack(spacing: 6) {
                        pauseResumeButton(for: snapshot, compact: true)
                        toggleButton(for: snapshot, compact: true)
                    }
                    .frame(width: 108)
                } else {
                    toggleButton(for: snapshot, compact: false)
                        .frame(width: 120)
                }
            }

            Rectangle()
                .fill(SlumberWidgetTheme.divider)
                .frame(height: 1)

            // Middle: Opt-in Quick Trackers OR Today's Sleep Summary Cards
            if snapshot.hasQuickTrackers {
                WidgetQuickTrackersGrid(
                    snapshot: snapshot,
                    referenceDate: entry.date,
                    compact: isCompactTrackers
                )

                Spacer(minLength: 0)

                Rectangle()
                    .fill(SlumberWidgetTheme.divider)
                    .frame(height: 1)

                HStack(spacing: 6) {
                    Text("TODAY")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(SlumberWidgetTheme.mutedText)
                        .tracking(0.5)

                    WidgetTodaySummaryStrip(snapshot: snapshot, includeSleep: true)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("TODAY'S SLEEP")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(SlumberWidgetTheme.mutedText)
                        .tracking(0.5)

                    HStack(spacing: 10) {
                        largeStatCard(
                            title: "Total Sleep",
                            value: WidgetTimeFormatting.shortDuration(snapshot.todaySleepSeconds),
                            symbol: "bed.double.fill",
                            color: accent.color
                        )
                        largeStatCard(
                            title: "Sessions",
                            value: "\(snapshot.todaySleepSessionCount)",
                            symbol: "moon.stars.fill",
                            color: accent.color
                        )
                    }
                }

                Spacer(minLength: 0)

                Text("Enable Diaper, Nursing, Bottle, or Pumping in Baby Profile for 1-tap quick logging here.")
                    .font(.caption2)
                    .foregroundStyle(SlumberWidgetTheme.mutedText.opacity(0.85))
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(2)
    }

    private func largeStatCard(title: LocalizedStringKey, value: String, symbol: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SlumberWidgetTheme.mutedText)
            }

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(SlumberWidgetTheme.softCream)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(SlumberWidgetTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(SlumberWidgetTheme.surfaceBorder, lineWidth: 1)
        )
    }

    // MARK: Large (Multi-Baby Stacked Cards)

    private func multiBabyLargeView(snapshots: [BabySleepSnapshot]) -> some View {
        VStack(spacing: 10) {
            ForEach(snapshots) { snapshot in
                let accent = snapshot.accentColor
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(accent.color)
                                    .frame(width: 8, height: 8)

                                Text(statusTitle(for: snapshot, showName: true))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(accent.color)
                                    .textCase(.uppercase)
                                    .tracking(0.4)
                                    .lineLimit(1)
                            }

                            if snapshot.isSleeping {
                                sleepTimerText(for: snapshot)
                                    .font(.system(size: 24, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(snapshot.isPaused ? accent.color.opacity(0.7) : accent.color)
                                    .lineLimit(1)
                            } else {
                                Text(awakeSummaryText(for: snapshot))
                                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                                    .foregroundStyle(SlumberWidgetTheme.softCream)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        HStack(spacing: 6) {
                            if snapshot.isSleeping {
                                pauseResumeIconButton(for: snapshot)
                            }
                            toggleButton(for: snapshot, compact: true)
                                .frame(width: 78)
                        }
                    }

                    Spacer(minLength: 0)

                    Rectangle()
                        .fill(SlumberWidgetTheme.divider)
                        .frame(height: 1)

                    WidgetTodaySummaryStrip(snapshot: snapshot, includeSleep: true)
                }
                .padding(12)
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
        let state = snapshot.isSleeping
            ? (snapshot.isPaused ? String(localized: "Paused") : String(localized: "Sleeping"))
            : String(localized: "Awake")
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

    private func pauseResumeButton(for snapshot: BabySleepSnapshot, compact: Bool = false) -> some View {
        let accent = snapshot.accentColor
        return Button(intent: TogglePauseSleepIntent(
            babyID: snapshot.id,
            babyName: snapshot.name,
            colorToken: snapshot.colorToken
        )) {
            HStack(spacing: 5) {
                Image(systemName: snapshot.isPaused ? "play.fill" : "pause.fill")
                    .font(.caption.weight(.semibold))
                Text(snapshot.isPaused ? "Resume" : "Pause")
                    .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
            }
            .foregroundStyle(accent.color)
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
                .frame(width: 34)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(accent.tint)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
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
                Text(compact ? (snapshot.isSleeping ? String(localized: "Wake") : String(localized: "Sleep")) : buttonTitle(for: snapshot))
                    .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
            }
            .foregroundStyle(snapshot.isSleeping ? SlumberWidgetTheme.softCream : accent.color)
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
        snapshot.isSleeping ? String(localized: "Wake Up") : String(localized: "Start Sleep")
    }

    private func buttonSymbol(for snapshot: BabySleepSnapshot) -> String {
        snapshot.isSleeping ? "sunrise.fill" : "moon.fill"
    }

    private func awakeSummaryText(for snapshot: BabySleepSnapshot) -> String {
        guard let lastSleepEnd = snapshot.lastSleepEnd,
              !SleepPredictionEngine.isAwakeDurationStale(since: lastSleepEnd, at: entry.date) else {
            return String(localized: "Ready to track")
        }
        return Self.formatAwakeDuration(since: lastSleepEnd, at: entry.date)
    }

    static func formatRelativeLastSleep(_ endDate: Date, at currentDate: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        formatter.dateTimeStyle = .named
        return formatter.localizedString(for: endDate, relativeTo: currentDate)
    }

    static func formatAwakeDuration(since endDate: Date, at currentDate: Date) -> String {
        let totalMinutes = max(0, Int(currentDate.timeIntervalSince(endDate) / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60

        if hours > 0 && minutes > 0 {
            return String(localized: "Awake for \(hours)h \(minutes)m")
        } else if hours > 0 {
            return String(localized: "Awake for \(hours)h")
        } else {
            return String(localized: "Awake for \(minutes)m")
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
                    SlumberWidgetTheme.containerBackground
                }
        }
        .configurationDisplayName("Sleep Tracker")
        .description("Track baby sleep sessions and quick trackers directly from your Home Screen or Lock Screen.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

// MARK: - Previews

#Preview("Sleeping - Small", as: .systemSmall) {
    SleepTrackerWidget()
} timeline: {
    SleepTrackerEntry(
        date: .now,
        babies: [BabySleepSnapshot.placeholder(name: "Maya", isSleeping: true)],
        isPinnedToSingleBaby: false
    )
}

#Preview("Two Babies - Medium", as: .systemMedium) {
    SleepTrackerWidget()
} timeline: {
    SleepTrackerEntry(
        date: .now,
        babies: [
            BabySleepSnapshot.placeholder(name: "Maya", colorToken: BabyColor.amber.rawValue, isSleeping: true),
            BabySleepSnapshot.placeholder(name: "Leo", colorToken: BabyColor.sky.rawValue, isSleeping: false)
        ],
        isPinnedToSingleBaby: false
    )
}

#Preview("Full Dashboard - Large", as: .systemLarge) {
    SleepTrackerWidget()
} timeline: {
    SleepTrackerEntry(
        date: .now,
        babies: [BabySleepSnapshot.placeholder(name: "Maya", isSleeping: true, withQuickTrackers: true)],
        isPinnedToSingleBaby: true
    )
}
