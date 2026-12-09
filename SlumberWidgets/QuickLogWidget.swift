import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Timeline Entry & Provider

struct QuickLogEntry: TimelineEntry {
    let date: Date
    let snapshot: BabySleepSnapshot

    var needsMinuteRefresh: Bool {
        snapshot.needsMinuteRefresh
    }
}

struct QuickLogProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> QuickLogEntry {
        QuickLogEntry(
            date: .now,
            snapshot: BabySleepSnapshot.placeholder(name: "Maya", isSleeping: false, withQuickTrackers: true)
        )
    }

    func snapshot(for configuration: SelectBabyWidgetIntent, in context: Context) async -> QuickLogEntry {
        if context.isPreview {
            return placeholder(in: context)
        }
        return await fetchEntry(for: configuration, at: .now)
    }

    func timeline(for configuration: SelectBabyWidgetIntent, in context: Context) async -> Timeline<QuickLogEntry> {
        let now = Date()
        let current = await fetchEntry(for: configuration, at: now)

        guard current.needsMinuteRefresh else {
            return Timeline(entries: [current], policy: .never)
        }

        let entries: [QuickLogEntry] = (0..<60).compactMap { minuteOffset in
            guard let entryDate = Calendar.current.date(byAdding: .minute, value: minuteOffset, to: now) else {
                return nil
            }
            return QuickLogEntry(date: entryDate, snapshot: current.snapshot)
        }
        return Timeline(entries: entries, policy: .atEnd)
    }

    @MainActor
    private func fetchEntry(for configuration: SelectBabyWidgetIntent, at date: Date) async -> QuickLogEntry {
        let result = await WidgetSnapshotLoader.load(for: configuration, at: date)
        let snapshot = result.babies.first ?? BabySleepSnapshot.placeholder(
            name: "Baby",
            hasCustomName: false,
            withQuickTrackers: false,
            now: date
        )
        return QuickLogEntry(date: date, snapshot: snapshot)
    }
}

// MARK: - Views

struct QuickLogWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: QuickLogEntry

    var body: some View {
        switch family {
        case .systemLarge:
            largeView(for: entry.snapshot)
        default:
            mediumView(for: entry.snapshot)
        }
    }

    // MARK: Medium

    private func mediumView(for snapshot: BabySleepSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            mediumHeader(for: snapshot)

            if !snapshot.hasQuickTrackers {
                emptyQuickTrackersView(compact: true)
            } else if snapshot.enabledQuickTrackerCount <= 2 {
                Spacer(minLength: 0)
                WidgetQuickTrackersGrid(
                    snapshot: snapshot,
                    referenceDate: entry.date,
                    compact: true
                )
                Spacer(minLength: 0)
            } else {
                // 3 or 4 trackers enabled: 2 compact rows so every enabled tracker fits cleanly in Medium.
                compactTwoRowGrid(for: snapshot)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(2)
    }

    private func mediumHeader(for snapshot: BabySleepSnapshot) -> some View {
        let accent = snapshot.accentColor
        return HStack(spacing: 6) {
            Circle()
                .fill(accent.color)
                .frame(width: 7, height: 7)

            Text(snapshot.hasCustomName ? "\(snapshot.name) · Quick Log" : "Quick Log")
                .font(.caption.weight(.bold))
                .foregroundStyle(SlumberWidgetTheme.softCream)
                .lineLimit(1)

            Spacer(minLength: 4)

            if let pumpStart = snapshot.activePumpStart {
                HStack(spacing: 4) {
                    Image(systemName: "waterbottle.fill")
                        .font(.system(size: 9, weight: .semibold))
                    Text(pumpStart, style: .timer)
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                }
                .foregroundStyle(SlumberWidgetTheme.pump)
            } else if snapshot.hasQuickTrackers {
                WidgetTodaySummaryStrip(snapshot: snapshot, includeSleep: false)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    @ViewBuilder
    private func compactTwoRowGrid(for snapshot: BabySleepSnapshot) -> some View {
        VStack(spacing: 6) {
            // Row 1: Diaper & Nursing
            if snapshot.trackDiapers && snapshot.trackNursing {
                HStack(spacing: 8) {
                    compactDiaperSegment(for: snapshot)
                    compactNursingSegment(for: snapshot)
                }
            } else if snapshot.trackDiapers {
                WidgetDiaperRow(snapshot: snapshot, referenceDate: entry.date, compact: true)
            } else if snapshot.trackNursing {
                WidgetNursingRow(snapshot: snapshot, referenceDate: entry.date, compact: true)
            }

            // Row 2: Bottle & Pump
            if snapshot.trackBottle && snapshot.trackPumping {
                HStack(alignment: .bottom, spacing: 8) {
                    WidgetBottleControl(snapshot: snapshot, referenceDate: entry.date, compact: true)
                        .frame(maxWidth: .infinity)
                    WidgetPumpControl(snapshot: snapshot, referenceDate: entry.date, compact: true)
                        .frame(maxWidth: .infinity)
                }
            } else if snapshot.trackBottle {
                WidgetBottleControl(snapshot: snapshot, referenceDate: entry.date, compact: true)
            } else if snapshot.trackPumping {
                WidgetPumpControl(snapshot: snapshot, referenceDate: entry.date, compact: true)
            }
        }
    }

    private func compactDiaperSegment(for snapshot: BabySleepSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("Diaper")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(SlumberWidgetTheme.mutedText)
                Spacer(minLength: 2)
                if let lastTime = snapshot.lastDiaperTime {
                    Text(WidgetTimeFormatting.relativeAgo(from: lastTime, to: entry.date))
                        .font(.system(size: 9))
                        .foregroundStyle(SlumberWidgetTheme.mutedText.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            HStack(spacing: 0) {
                ForEach(Array(DiaperKind.allCases.enumerated()), id: \.element.id) { index, kind in
                    Button(intent: LogDiaperIntent(
                        kind: kind,
                        babyID: snapshot.id,
                        babyName: snapshot.name,
                        colorToken: snapshot.colorToken
                    )) {
                        WidgetDiaperIcon(kind: kind, size: 12)
                            .frame(maxWidth: .infinity)
                            .frame(height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < DiaperKind.allCases.count - 1 {
                        Rectangle()
                            .fill(SlumberWidgetTheme.divider)
                            .frame(width: 1, height: 16)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(SlumberWidgetTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(SlumberWidgetTheme.surfaceBorder, lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity)
    }

    private func compactNursingSegment(for snapshot: BabySleepSnapshot) -> some View {
        let lastSide = snapshot.lastNursingSide
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                HStack(spacing: 3) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(SlumberWidgetTheme.nursing)
                    Text("Nurse")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(SlumberWidgetTheme.mutedText)
                }
                Spacer(minLength: 2)
                if let lastTime = snapshot.lastNursingTime {
                    Text(WidgetTimeFormatting.relativeAgo(from: lastTime, to: entry.date))
                        .font(.system(size: 9))
                        .foregroundStyle(SlumberWidgetTheme.mutedText.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            HStack(spacing: 0) {
                ForEach(Array(NursingSide.allCases.enumerated()), id: \.element.id) { index, side in
                    let isLast = lastSide == side
                    Button(intent: LogNursingIntent(
                        side: side,
                        babyID: snapshot.id,
                        babyName: snapshot.name,
                        colorToken: snapshot.colorToken
                    )) {
                        HStack(spacing: 2) {
                            if isLast {
                                Circle()
                                    .fill(SlumberWidgetTheme.nursing)
                                    .frame(width: 4, height: 4)
                            }
                            Text(side == .both ? "L+R" : side.shortLabel)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(isLast ? SlumberWidgetTheme.nursing : SlumberWidgetTheme.softCream)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < NursingSide.allCases.count - 1 {
                        Rectangle()
                            .fill(SlumberWidgetTheme.divider)
                            .frame(width: 1, height: 16)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(SlumberWidgetTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(SlumberWidgetTheme.surfaceBorder, lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Large

    private func largeView(for snapshot: BabySleepSnapshot) -> some View {
        let accent = snapshot.accentColor
        return VStack(alignment: .leading, spacing: 12) {
            // Header with baby name & 1-tap Sleep status pill
            HStack(spacing: 8) {
                Circle()
                    .fill(accent.color)
                    .frame(width: 9, height: 9)

                Text(snapshot.hasCustomName ? "\(snapshot.name) · Quick Log" : "Quick Log")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(SlumberWidgetTheme.softCream)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Button(intent: ToggleSleepIntent(
                    babyID: snapshot.id,
                    babyName: snapshot.name,
                    colorToken: snapshot.colorToken
                )) {
                    HStack(spacing: 5) {
                        Image(systemName: snapshot.isSleeping ? "moon.zzz.fill" : "moon.fill")
                            .font(.caption2.weight(.semibold))
                        if snapshot.isSleeping, let timerStart = snapshot.effectiveTimerStartDate ?? snapshot.activeSleepStart {
                            if snapshot.isPaused, let seconds = snapshot.pausedElapsedSeconds {
                                Text(SleepTrackerWidgetEntryView.formatTimer(seconds: seconds))
                                    .font(.caption2.weight(.bold))
                                    .monospacedDigit()
                            } else {
                                Text(timerStart, style: .timer)
                                    .font(.caption2.weight(.bold))
                                    .monospacedDigit()
                                    .frame(maxWidth: 48)
                            }
                        } else {
                            Text("Sleep")
                                .font(.caption2.weight(.bold))
                        }
                    }
                    .foregroundStyle(accent.color)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(accent.tint)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(accent.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            Rectangle()
                .fill(SlumberWidgetTheme.divider)
                .frame(height: 1)

            if snapshot.hasQuickTrackers {
                WidgetQuickTrackersGrid(
                    snapshot: snapshot,
                    referenceDate: entry.date,
                    compact: false
                )

                Spacer(minLength: 0)

                Rectangle()
                    .fill(SlumberWidgetTheme.divider)
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 6) {
                    Text("TODAY'S TOTALS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(SlumberWidgetTheme.mutedText)
                        .tracking(0.5)

                    WidgetTodaySummaryStrip(snapshot: snapshot, includeSleep: true)
                }
            } else {
                emptyQuickTrackersView(compact: false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(2)
    }

    private func emptyQuickTrackersView(compact: Bool) -> some View {
        VStack(spacing: compact ? 6 : 10) {
            Spacer(minLength: 0)

            HStack(spacing: 8) {
                WidgetDiaperIcon(kind: .wet, size: compact ? 13 : 16)
                Image(systemName: "heart.fill")
                    .font(.system(size: compact ? 12 : 15, weight: .semibold))
                    .foregroundStyle(SlumberWidgetTheme.nursing)
                WidgetBabyBottleIcon(size: compact ? 13 : 16)
                Image(systemName: "waterbottle.fill")
                    .font(.system(size: compact ? 12 : 15, weight: .semibold))
                    .foregroundStyle(SlumberWidgetTheme.pump)
            }

            Text("No Quick Trackers Enabled")
                .font(compact ? .caption.weight(.bold) : .subheadline.weight(.bold))
                .foregroundStyle(SlumberWidgetTheme.softCream)

            Text("Turn on Diaper, Nursing, Bottle, or Pumping in Baby Profile.")
                .font(compact ? .caption2 : .caption)
                .foregroundStyle(SlumberWidgetTheme.mutedText)
                .multilineTextAlignment(.center)
                .lineLimit(2)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Widget Definition

struct QuickLogWidget: Widget {
    let kind: String = "QuickLogWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectBabyWidgetIntent.self,
            provider: QuickLogProvider()
        ) { entry in
            QuickLogWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) {
                    SlumberWidgetTheme.containerBackground
                }
        }
        .configurationDisplayName("Quick Log")
        .description("One-tap logging for Diapers, Nursing, Bottle, and Pumping.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

// MARK: - Previews

#Preview("Quick Log - Medium (All 4)", as: .systemMedium) {
    QuickLogWidget()
} timeline: {
    QuickLogEntry(
        date: .now,
        snapshot: BabySleepSnapshot.placeholder(name: "Maya", isSleeping: false, withQuickTrackers: true)
    )
}

#Preview("Quick Log - Large (All 4)", as: .systemLarge) {
    QuickLogWidget()
} timeline: {
    QuickLogEntry(
        date: .now,
        snapshot: BabySleepSnapshot.placeholder(name: "Maya", isSleeping: true, withQuickTrackers: true)
    )
}
