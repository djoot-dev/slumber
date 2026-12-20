import AppIntents
import Foundation
import SwiftData
import SwiftUI
import WidgetKit

// MARK: - Shared Widget Theme & Palette

enum SlumberWidgetTheme {
    static let backgroundTop = Color(red: 0.05, green: 0.05, blue: 0.07)
    static let backgroundBottom = Color(red: 0.09, green: 0.07, blue: 0.10)
    static let softCream = Color(red: 0.95, green: 0.91, blue: 0.84)
    static let mutedText = Color(red: 0.62, green: 0.58, blue: 0.54)
    static let surface = Color.white.opacity(0.06)
    static let surfaceBorder = Color.white.opacity(0.09)
    static let divider = Color.white.opacity(0.08)

    static let wet = Color(red: 0.376, green: 0.647, blue: 0.980)      // #60A5FA
    static let dirty = Color(red: 0.776, green: 0.545, blue: 0.349)    // #C68B59
    static let nursing = Color(red: 0.655, green: 0.545, blue: 0.980)  // #A78BFA
    static let bottle = Color(red: 0.976, green: 0.451, blue: 0.357)   // #F9735B
    static let pump = Color(red: 0.925, green: 0.420, blue: 0.565)     // #EC6B90
    static let success = Color(red: 0.369, green: 0.729, blue: 0.549)  // #5EBA8C

    static var containerBackground: some View {
        LinearGradient(
            colors: [backgroundTop, backgroundBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - Vector Icons (Matching Main App)

struct WidgetBabyBottleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 16.0
        let sy = rect.height / 16.0

        var path = Path()
        path.addRoundedRect(
            in: CGRect(x: rect.minX + 6.5 * sx, y: rect.minY + 0.8 * sy, width: 3.0 * sx, height: 2.8 * sy),
            cornerSize: CGSize(width: 1.5 * sx, height: 1.5 * sy)
        )
        path.addRoundedRect(
            in: CGRect(x: rect.minX + 4.4 * sx, y: rect.minY + 3.8 * sy, width: 7.2 * sx, height: 2.0 * sy),
            cornerSize: CGSize(width: 1.0 * sx, height: 1.0 * sy)
        )
        path.addRoundedRect(
            in: CGRect(x: rect.minX + 3.6 * sx, y: rect.minY + 6.4 * sy, width: 8.8 * sx, height: 8.8 * sy),
            cornerSize: CGSize(width: 2.4 * sx, height: 2.4 * sy)
        )
        return path
    }
}

struct WidgetBabyBottleIcon: View {
    var size: CGFloat = 12
    var color: Color = SlumberWidgetTheme.bottle

    var body: some View {
        WidgetBabyBottleShape()
            .fill(color)
            .frame(width: size, height: size)
    }
}

struct WidgetDirtySwirlShape: Shape {
    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 16.0
        let sy = rect.height / 16.0
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }

        var path = Path()
        path.move(to: pt(8.6, 1.5))
        path.addCurve(to: pt(7.1, 4.2), control1: pt(8.9, 2.7), control2: pt(8.1, 3.7))
        path.addCurve(to: pt(11.2, 7.1), control1: pt(9.4, 4.3), control2: pt(11.2, 5.4))
        path.addCurve(to: pt(11.0, 8.0), control1: pt(11.2, 7.4), control2: pt(11.1, 7.7))
        path.addCurve(to: pt(14.0, 11.4), control1: pt(12.7, 8.4), control2: pt(14.0, 9.7))
        path.addCurve(to: pt(10.2, 14.5), control1: pt(14.0, 13.3), control2: pt(12.4, 14.5))
        path.addLine(to: pt(5.8, 14.5))
        path.addCurve(to: pt(2.0, 11.4), control1: pt(3.6, 14.5), control2: pt(2.0, 13.3))
        path.addCurve(to: pt(5.0, 8.0), control1: pt(2.0, 9.7), control2: pt(3.3, 8.4))
        path.addCurve(to: pt(4.8, 7.1), control1: pt(4.9, 7.7), control2: pt(4.8, 7.4))
        path.addCurve(to: pt(7.7, 4.2), control1: pt(4.8, 5.5), control2: pt(6.2, 4.4))
        path.addCurve(to: pt(8.6, 1.5), control1: pt(6.8, 3.6), control2: pt(6.8, 2.1))
        path.closeSubpath()
        return path
    }
}

struct WidgetDiaperIcon: View {
    let kind: DiaperKind
    var size: CGFloat = 11

    var body: some View {
        switch kind {
        case .wet:
            Image(systemName: "drop.fill")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(SlumberWidgetTheme.wet)

        case .dirty:
            WidgetDirtySwirlShape()
                .fill(SlumberWidgetTheme.dirty)
                .frame(width: size, height: size)

        case .both:
            HStack(spacing: -1.5) {
                Image(systemName: "drop.fill")
                    .font(.system(size: size * 0.88, weight: .semibold))
                    .foregroundStyle(SlumberWidgetTheme.wet)
                WidgetDirtySwirlShape()
                    .fill(SlumberWidgetTheme.dirty)
                    .frame(width: size * 0.92, height: size * 0.92)
                    .offset(y: size * 0.08)
            }
        }
    }
}

// MARK: - Shared Snapshot Model

struct BabySleepSnapshot: Identifiable, Sendable {
    let id: UUID
    let name: String
    let hasCustomName: Bool
    let colorToken: String

    // Sleep state
    let activeSleepStart: Date?
    let effectiveTimerStartDate: Date?
    let isPaused: Bool
    let pausedElapsedSeconds: Int?
    let lastSleepEnd: Date?

    // Opt-in quick tracker flags
    let trackDiapers: Bool
    let trackNursing: Bool
    let trackBottle: Bool
    let trackPumping: Bool

    // Quick tracker latest state
    let lastDiaperTime: Date?
    let lastDiaperKind: DiaperKind?
    let lastNursingTime: Date?
    let lastNursingSide: NursingSide?
    let lastBottleTime: Date?
    let defaultBottleMl: Int
    let activePumpStart: Date?
    let lastPumpEnd: Date?
    let lastPumpTotalMl: Int?
    let volumeUnit: VolumeUnit

    // Today's totals
    let todaySleepSeconds: TimeInterval
    let todaySleepSessionCount: Int
    let todayWetDiapers: Int
    let todayDirtyDiapers: Int
    let todayNursingCount: Int
    let todayBottleMl: Int
    let todayPumpedMl: Int

    // Transient instant-log confirmation feedback
    let recentFeedback: WidgetInstantLogFeedback?

    var isSleeping: Bool {
        activeSleepStart != nil
    }

    var isPumping: Bool {
        activePumpStart != nil
    }

    var accentColor: BabyColor {
        BabyColor.from(token: colorToken)
    }

    var hasQuickTrackers: Bool {
        trackDiapers || trackNursing || trackBottle || trackPumping
    }

    var enabledQuickTrackerCount: Int {
        (trackDiapers ? 1 : 0) + (trackNursing ? 1 : 0) + (trackBottle ? 1 : 0) + (trackPumping ? 1 : 0)
    }

    /// True if any displayed relative timestamp ("Awake for...", "15m ago") needs periodic minute updates.
    var needsMinuteRefresh: Bool {
        if !isSleeping,
           let lastSleepEnd,
           !SleepPredictionEngine.isAwakeDurationStale(since: lastSleepEnd) {
            return true
        }
        if trackDiapers && lastDiaperTime != nil { return true }
        if trackNursing && lastNursingTime != nil { return true }
        if trackBottle && lastBottleTime != nil { return true }
        if trackPumping && !isPumping && lastPumpEnd != nil { return true }
        return false
    }

    init(
        id: UUID,
        name: String,
        hasCustomName: Bool,
        colorToken: String,
        activeSleepStart: Date?,
        effectiveTimerStartDate: Date?,
        isPaused: Bool,
        pausedElapsedSeconds: Int?,
        lastSleepEnd: Date?,
        trackDiapers: Bool = false,
        trackNursing: Bool = false,
        trackBottle: Bool = false,
        trackPumping: Bool = false,
        lastDiaperTime: Date? = nil,
        lastDiaperKind: DiaperKind? = nil,
        lastNursingTime: Date? = nil,
        lastNursingSide: NursingSide? = nil,
        lastBottleTime: Date? = nil,
        defaultBottleMl: Int = 120,
        activePumpStart: Date? = nil,
        lastPumpEnd: Date? = nil,
        lastPumpTotalMl: Int? = nil,
        volumeUnit: VolumeUnit = .defaultForLocale,
        todaySleepSeconds: TimeInterval = 0,
        todaySleepSessionCount: Int = 0,
        todayWetDiapers: Int = 0,
        todayDirtyDiapers: Int = 0,
        todayNursingCount: Int = 0,
        todayBottleMl: Int = 0,
        todayPumpedMl: Int = 0,
        recentFeedback: WidgetInstantLogFeedback? = nil
    ) {
        self.id = id
        self.name = name
        self.hasCustomName = hasCustomName
        self.colorToken = colorToken
        self.activeSleepStart = activeSleepStart
        self.effectiveTimerStartDate = effectiveTimerStartDate
        self.isPaused = isPaused
        self.pausedElapsedSeconds = pausedElapsedSeconds
        self.lastSleepEnd = lastSleepEnd
        self.trackDiapers = trackDiapers
        self.trackNursing = trackNursing
        self.trackBottle = trackBottle
        self.trackPumping = trackPumping
        self.lastDiaperTime = lastDiaperTime
        self.lastDiaperKind = lastDiaperKind
        self.lastNursingTime = lastNursingTime
        self.lastNursingSide = lastNursingSide
        self.lastBottleTime = lastBottleTime
        self.defaultBottleMl = defaultBottleMl
        self.activePumpStart = activePumpStart
        self.lastPumpEnd = lastPumpEnd
        self.lastPumpTotalMl = lastPumpTotalMl
        self.volumeUnit = volumeUnit
        self.todaySleepSeconds = todaySleepSeconds
        self.todaySleepSessionCount = todaySleepSessionCount
        self.todayWetDiapers = todayWetDiapers
        self.todayDirtyDiapers = todayDirtyDiapers
        self.todayNursingCount = todayNursingCount
        self.todayBottleMl = todayBottleMl
        self.todayPumpedMl = todayPumpedMl
        self.recentFeedback = recentFeedback
    }

    func clearingFeedback() -> BabySleepSnapshot {
        BabySleepSnapshot(
            id: id,
            name: name,
            hasCustomName: hasCustomName,
            colorToken: colorToken,
            activeSleepStart: activeSleepStart,
            effectiveTimerStartDate: effectiveTimerStartDate,
            isPaused: isPaused,
            pausedElapsedSeconds: pausedElapsedSeconds,
            lastSleepEnd: lastSleepEnd,
            trackDiapers: trackDiapers,
            trackNursing: trackNursing,
            trackBottle: trackBottle,
            trackPumping: trackPumping,
            lastDiaperTime: lastDiaperTime,
            lastDiaperKind: lastDiaperKind,
            lastNursingTime: lastNursingTime,
            lastNursingSide: lastNursingSide,
            lastBottleTime: lastBottleTime,
            defaultBottleMl: defaultBottleMl,
            activePumpStart: activePumpStart,
            lastPumpEnd: lastPumpEnd,
            lastPumpTotalMl: lastPumpTotalMl,
            volumeUnit: volumeUnit,
            todaySleepSeconds: todaySleepSeconds,
            todaySleepSessionCount: todaySleepSessionCount,
            todayWetDiapers: todayWetDiapers,
            todayDirtyDiapers: todayDirtyDiapers,
            todayNursingCount: todayNursingCount,
            todayBottleMl: todayBottleMl,
            todayPumpedMl: todayPumpedMl,
            recentFeedback: nil
        )
    }

    static func placeholder(
        name: String = "Maya",
        hasCustomName: Bool = true,
        colorToken: String = BabyColor.amber.rawValue,
        isSleeping: Bool = false,
        withQuickTrackers: Bool = true,
        now: Date = .now
    ) -> BabySleepSnapshot {
        BabySleepSnapshot(
            id: UUID(),
            name: name,
            hasCustomName: hasCustomName,
            colorToken: colorToken,
            activeSleepStart: isSleeping ? now.addingTimeInterval(-35 * 60) : nil,
            effectiveTimerStartDate: isSleeping ? now.addingTimeInterval(-35 * 60) : nil,
            isPaused: false,
            pausedElapsedSeconds: nil,
            lastSleepEnd: isSleeping ? nil : now.addingTimeInterval(-80 * 60),
            trackDiapers: withQuickTrackers,
            trackNursing: withQuickTrackers,
            trackBottle: withQuickTrackers,
            trackPumping: withQuickTrackers,
            lastDiaperTime: withQuickTrackers ? now.addingTimeInterval(-45 * 60) : nil,
            lastDiaperKind: withQuickTrackers ? .wet : nil,
            lastNursingTime: withQuickTrackers ? now.addingTimeInterval(-95 * 60) : nil,
            lastNursingSide: withQuickTrackers ? .left : nil,
            lastBottleTime: withQuickTrackers ? now.addingTimeInterval(-130 * 60) : nil,
            defaultBottleMl: 120,
            activePumpStart: nil,
            lastPumpEnd: withQuickTrackers ? now.addingTimeInterval(-180 * 60) : nil,
            lastPumpTotalMl: withQuickTrackers ? 110 : nil,
            volumeUnit: BabyProfileStore.volumeUnit,
            todaySleepSeconds: 5 * 3600 + 20 * 60,
            todaySleepSessionCount: 3,
            todayWetDiapers: 4,
            todayDirtyDiapers: 2,
            todayNursingCount: 5,
            todayBottleMl: 240,
            todayPumpedMl: 180
        )
    }
}

// MARK: - Shared Snapshot Loader

enum WidgetSnapshotLoader {
    @MainActor
    static func load(
        for configuration: SelectBabyWidgetIntent,
        at date: Date
    ) async -> (babies: [BabySleepSnapshot], isPinned: Bool) {
        do {
            // Open a fresh container/context per reload so cross-process writes from the main app
            // (including LiveActivityIntents like ToggleSleepIntent) are immediately visible.
            let container = try SharedModelContainer.makeFreshContainer()
            let context = ModelContext(container)
            let manager = TrackingManager(modelContext: context)

            let allBabies = try manager.fetchBabies()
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

            var eventsDescriptor = FetchDescriptor<TrackingEvent>(
                sortBy: [SortDescriptor(\.startTime, order: .reverse)]
            )
            eventsDescriptor.fetchLimit = max(targetBabies.count * 60, 120)
            let recentEvents = try context.fetch(eventsDescriptor)

            let calendar = Calendar.current
            let startOfToday = calendar.startOfDay(for: date)
            let volumeUnit = BabyProfileStore.volumeUnit
            let defaultBottleMl = BabyProfileStore.lastBottleMl

            var snapshots: [BabySleepSnapshot] = []
            for baby in targetBabies {
                let fallbackIndex = allBabies.firstIndex(where: { $0.id == baby.id }) ?? 0
                let recent = Array(recentEvents.filter { $0.baby?.id == baby.id }.prefix(60))
                let activeSleep = recent.first { $0.type == .sleep && $0.isActive }
                let pausedSeconds: Int? = if let activeSleep, activeSleep.isPaused {
                    Int(activeSleep.duration(at: activeSleep.pausedAt ?? date))
                } else {
                    nil
                }

                let lastSleepEnd: Date? = activeSleep == nil
                    ? recent.first { $0.type == .sleep && $0.endTime != nil }?.endTime
                    : nil

                let lastDiaper = recent.first { $0.type == .diaper }
                let lastNursing = recent.first { $0.type == .nursing }
                let lastBottle = recent.first { $0.type == .bottle }
                let activePump = recent.first { $0.type == .pump && $0.isActive }
                let lastCompletedPump = recent.first { $0.type == .pump && !$0.isActive }

                // Compute today's summary stats
                var todaySleepSeconds: TimeInterval = 0
                var todaySleepCount = 0
                var todayWet = 0
                var todayDirty = 0
                var todayNursing = 0
                var todayBottleMl = 0
                var todayPumpedMl = 0

                for event in recent {
                    switch event.type {
                    case .sleep:
                        let eventEnd = event.endTime ?? (event.pausedAt ?? date)
                        if eventEnd >= startOfToday {
                            let intervals = event.pauseIntervals
                            if !intervals.isEmpty {
                                for segment in event.asleepSegments(at: date) {
                                    let overlapStart = max(segment.start, startOfToday)
                                    let overlapEnd = min(segment.end, date)
                                    if overlapEnd > overlapStart {
                                        todaySleepSeconds += overlapEnd.timeIntervalSince(overlapStart)
                                    }
                                }
                            } else {
                                let overlapStart = max(event.startTime, startOfToday)
                                let overlapEnd = min(eventEnd, date)
                                let rawSpan = max(0, overlapEnd.timeIntervalSince(overlapStart))
                                let totalSpan = max(1, eventEnd.timeIntervalSince(event.startTime))
                                let pausedFraction = min(1, event.effectivePausedDuration / totalSpan)
                                todaySleepSeconds += rawSpan * (1 - pausedFraction)
                            }
                            todaySleepCount += 1
                        }
                    case .diaper:
                        if event.startTime >= startOfToday {
                            switch event.diaperKind {
                            case .wet: todayWet += 1
                            case .dirty: todayDirty += 1
                            case .both:
                                todayWet += 1
                                todayDirty += 1
                            case nil: break
                            }
                        }
                    case .nursing:
                        if event.startTime >= startOfToday {
                            todayNursing += 1
                        }
                    case .bottle:
                        if event.startTime >= startOfToday {
                            todayBottleMl += event.bottleMl ?? 0
                        }
                    case .pump:
                        if event.startTime >= startOfToday {
                            todayPumpedMl += event.pumpTotalMl ?? 0
                        }
                    }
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
                        lastSleepEnd: lastSleepEnd,
                        trackDiapers: baby.trackDiapers,
                        trackNursing: baby.trackNursing,
                        trackBottle: baby.trackBottle,
                        trackPumping: baby.trackPumping,
                        lastDiaperTime: lastDiaper?.startTime,
                        lastDiaperKind: lastDiaper?.diaperKind,
                        lastNursingTime: lastNursing?.startTime,
                        lastNursingSide: lastNursing?.nursingSide,
                        lastBottleTime: lastBottle?.startTime,
                        defaultBottleMl: defaultBottleMl,
                        activePumpStart: activePump?.startTime,
                        lastPumpEnd: lastCompletedPump?.endTime ?? lastCompletedPump?.startTime,
                        lastPumpTotalMl: lastCompletedPump?.pumpTotalMl,
                        volumeUnit: volumeUnit,
                        todaySleepSeconds: todaySleepSeconds,
                        todaySleepSessionCount: todaySleepCount,
                        todayWetDiapers: todayWet,
                        todayDirtyDiapers: todayDirty,
                        todayNursingCount: todayNursing,
                        todayBottleMl: todayBottleMl,
                        todayPumpedMl: todayPumpedMl,
                        recentFeedback: BabyProfileStore.recentWidgetFeedback(forBabyID: baby.id, at: date)
                    )
                )
            }

            return (snapshots, isPinned)
        } catch {
            return ([], false)
        }
    }
}

// MARK: - Formatting & Timeline Helpers

enum WidgetTimelineSchedule {
    /// Duration to show the instant-log checkmark before automatically reverting to the resting button state.
    static let feedbackClearDelay: TimeInterval = 1.8

    /// Lightweight refresh offsets (in minutes) to keep relative labels fresh without exceeding WidgetKit's archive/memory limits.
    static let refreshMinuteOffsets: [Int] = [1, 5, 10, 15, 30, 45, 60]
}

enum WidgetTimeFormatting {
    static func relativeAgo(from date: Date, to referenceDate: Date) -> String {
        let minutes = max(0, Int(referenceDate.timeIntervalSince(date) / 60))
        if minutes < 1 {
            return String(localized: "Just now")
        }
        let hours = minutes / 60
        let mins = minutes % 60
        if hours > 0 && mins > 0 {
            return String(localized: "\(hours)h \(mins)m ago")
        } else if hours > 0 {
            return String(localized: "\(hours)h ago")
        } else {
            return String(localized: "\(mins)m ago")
        }
    }

    static func shortDuration(_ interval: TimeInterval) -> String {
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
}

// MARK: - Reusable Quick Tracker Widget Controls

struct WidgetDiaperRow: View {
    let snapshot: BabySleepSnapshot
    let referenceDate: Date
    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 4) {
            HStack {
                Text("Diaper")
                    .font(.system(size: compact ? 10 : 11, weight: .semibold))
                    .foregroundStyle(SlumberWidgetTheme.mutedText)

                Spacer(minLength: 4)

                if let lastTime = snapshot.lastDiaperTime {
                    Text(WidgetTimeFormatting.relativeAgo(from: lastTime, to: referenceDate))
                        .font(.system(size: compact ? 10 : 11))
                        .foregroundStyle(SlumberWidgetTheme.mutedText.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            HStack(spacing: 0) {
                ForEach(Array(DiaperKind.allCases.enumerated()), id: \.element.id) { index, kind in
                    let isFlashed = snapshot.recentFeedback?.kind == .diaper(kind)
                    Button(intent: LogDiaperIntent(
                        kind: kind,
                        babyID: snapshot.id,
                        babyName: snapshot.name,
                        colorToken: snapshot.colorToken
                    )) {
                        HStack(spacing: compact ? 3 : 4) {
                            if isFlashed {
                                Image(systemName: "checkmark")
                                    .font(.system(size: compact ? 11 : 12, weight: .bold))
                                    .foregroundStyle(SlumberWidgetTheme.success)
                            } else {
                                WidgetDiaperIcon(kind: kind, size: compact ? 10 : 11)
                                Text(kind.label)
                                    .font(.system(size: compact ? 11 : 12, weight: .semibold))
                                    .foregroundStyle(SlumberWidgetTheme.softCream)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: compact ? 30 : 34)
                        .background(isFlashed ? SlumberWidgetTheme.success.opacity(0.22) : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < DiaperKind.allCases.count - 1 {
                        Rectangle()
                            .fill(SlumberWidgetTheme.divider)
                            .frame(width: 1, height: compact ? 16 : 20)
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
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

struct WidgetNursingRow: View {
    let snapshot: BabySleepSnapshot
    let referenceDate: Date
    var compact: Bool = false

    var body: some View {
        let lastSide = snapshot.lastNursingSide

        VStack(alignment: .leading, spacing: compact ? 3 : 4) {
            HStack {
                HStack(spacing: 3) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: compact ? 8 : 9, weight: .semibold))
                        .foregroundStyle(SlumberWidgetTheme.nursing)
                    Text("Nursing")
                        .font(.system(size: compact ? 10 : 11, weight: .semibold))
                        .foregroundStyle(SlumberWidgetTheme.mutedText)
                }

                Spacer(minLength: 4)

                if let lastTime = snapshot.lastNursingTime {
                    let ago = WidgetTimeFormatting.relativeAgo(from: lastTime, to: referenceDate)
                    let label = lastSide.map { "\(ago) · \($0.shortLabel)" } ?? ago
                    Text(label)
                        .font(.system(size: compact ? 10 : 11))
                        .foregroundStyle(SlumberWidgetTheme.mutedText.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            HStack(spacing: 0) {
                ForEach(Array(NursingSide.allCases.enumerated()), id: \.element.id) { index, side in
                    let isLast = lastSide == side
                    let isFlashed = snapshot.recentFeedback?.kind == .nursing(side)
                    Button(intent: LogNursingIntent(
                        side: side,
                        babyID: snapshot.id,
                        babyName: snapshot.name,
                        colorToken: snapshot.colorToken
                    )) {
                        HStack(spacing: 4) {
                            if isFlashed {
                                Image(systemName: "checkmark")
                                    .font(.system(size: compact ? 11 : 12, weight: .bold))
                                    .foregroundStyle(SlumberWidgetTheme.success)
                            } else {
                                if isLast {
                                    Circle()
                                        .fill(SlumberWidgetTheme.nursing)
                                        .frame(width: 5, height: 5)
                                }
                                Text(side.shortLabel)
                                    .font(.system(size: compact ? 11 : 12, weight: .semibold))
                                    .foregroundStyle(isLast ? SlumberWidgetTheme.nursing : SlumberWidgetTheme.softCream)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: compact ? 30 : 34)
                        .background(isFlashed ? SlumberWidgetTheme.success.opacity(0.22) : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < NursingSide.allCases.count - 1 {
                        Rectangle()
                            .fill(SlumberWidgetTheme.divider)
                            .frame(width: 1, height: compact ? 16 : 20)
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
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

struct WidgetBottleControl: View {
    let snapshot: BabySleepSnapshot
    let referenceDate: Date
    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 4) {
            HStack {
                HStack(spacing: 3) {
                    WidgetBabyBottleIcon(size: compact ? 9 : 10)
                    Text("Bottle")
                        .font(.system(size: compact ? 10 : 11, weight: .semibold))
                        .foregroundStyle(SlumberWidgetTheme.mutedText)
                }

                Spacer(minLength: 4)

                if let lastTime = snapshot.lastBottleTime {
                    Text(WidgetTimeFormatting.relativeAgo(from: lastTime, to: referenceDate))
                        .font(.system(size: compact ? 10 : 11))
                        .foregroundStyle(SlumberWidgetTheme.mutedText.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            let isFlashed = snapshot.recentFeedback?.kind == .bottle
            Button(intent: LogBottleIntent(
                volumeMl: snapshot.defaultBottleMl,
                babyID: snapshot.id,
                babyName: snapshot.name,
                colorToken: snapshot.colorToken
            )) {
                HStack(spacing: 5) {
                    if isFlashed {
                        Image(systemName: "checkmark")
                            .font(.system(size: compact ? 11 : 12, weight: .bold))
                            .foregroundStyle(SlumberWidgetTheme.success)
                        Text("Logged")
                            .font(.system(size: compact ? 11 : 12, weight: .semibold))
                            .foregroundStyle(SlumberWidgetTheme.success)
                            .lineLimit(1)
                    } else {
                        WidgetBabyBottleIcon(size: compact ? 11 : 12)
                        Text("Log \(snapshot.volumeUnit.format(ml: snapshot.defaultBottleMl))")
                            .font(.system(size: compact ? 11 : 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(SlumberWidgetTheme.softCream)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: compact ? 30 : 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isFlashed ? SlumberWidgetTheme.success.opacity(0.22) : SlumberWidgetTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isFlashed ? SlumberWidgetTheme.success.opacity(0.45) : SlumberWidgetTheme.surfaceBorder,
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(.plain)
        }
    }
}

struct WidgetPumpControl: View {
    let snapshot: BabySleepSnapshot
    let referenceDate: Date
    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 3 : 4) {
            HStack {
                Text("Pump")
                    .font(.system(size: compact ? 10 : 11, weight: .semibold))
                    .foregroundStyle(snapshot.isPumping ? SlumberWidgetTheme.pump : SlumberWidgetTheme.mutedText)

                Spacer(minLength: 4)

                if let activeStart = snapshot.activePumpStart {
                    Text(activeStart, style: .timer)
                        .font(.system(size: compact ? 10 : 11, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SlumberWidgetTheme.pump)
                        .multilineTextAlignment(.trailing)
                } else if let lastPump = snapshot.lastPumpEnd {
                    Text(WidgetTimeFormatting.relativeAgo(from: lastPump, to: referenceDate))
                        .font(.system(size: compact ? 10 : 11))
                        .foregroundStyle(SlumberWidgetTheme.mutedText.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            if snapshot.isPumping {
                Button(intent: StopPumpAndOpenAppIntent(
                    babyID: snapshot.id,
                    babyName: snapshot.name,
                    colorToken: snapshot.colorToken
                )) {
                    pumpButtonLabel
                }
                .buttonStyle(.plain)
            } else {
                Button(intent: TogglePumpIntent(
                    babyID: snapshot.id,
                    babyName: snapshot.name,
                    colorToken: snapshot.colorToken
                )) {
                    pumpButtonLabel
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var pumpButtonLabel: some View {
        HStack(spacing: 5) {
            Image(systemName: snapshot.isPumping ? "stop.fill" : "waterbottle.fill")
                .font(.system(size: compact ? 10 : 11, weight: .semibold))
                .foregroundStyle(SlumberWidgetTheme.pump)

            Text(snapshot.isPumping ? String(localized: "Stop Pump") : (compact ? String(localized: "Pump") : String(localized: "Start Pump")))
                .font(.system(size: compact ? 11 : 12, weight: .semibold))
                .foregroundStyle(snapshot.isPumping ? SlumberWidgetTheme.pump : SlumberWidgetTheme.softCream)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: compact ? 30 : 34)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(snapshot.isPumping ? SlumberWidgetTheme.pump.opacity(0.16) : SlumberWidgetTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    snapshot.isPumping ? SlumberWidgetTheme.pump.opacity(0.42) : SlumberWidgetTheme.surfaceBorder,
                    lineWidth: 1
                )
        )
    }
}

/// Arranges only the baby's enabled quick trackers cleanly inside a widget without clipping.
struct WidgetQuickTrackersGrid: View {
    let snapshot: BabySleepSnapshot
    let referenceDate: Date
    var compact: Bool = false

    var body: some View {
        VStack(spacing: compact ? 6 : 8) {
            if snapshot.trackDiapers {
                WidgetDiaperRow(snapshot: snapshot, referenceDate: referenceDate, compact: compact)
            }

            if snapshot.trackNursing {
                WidgetNursingRow(snapshot: snapshot, referenceDate: referenceDate, compact: compact)
            }

            if snapshot.trackBottle && snapshot.trackPumping {
                HStack(alignment: .bottom, spacing: 8) {
                    WidgetBottleControl(snapshot: snapshot, referenceDate: referenceDate, compact: compact)
                        .frame(maxWidth: .infinity)
                    WidgetPumpControl(snapshot: snapshot, referenceDate: referenceDate, compact: compact)
                        .frame(maxWidth: .infinity)
                }
            } else if snapshot.trackBottle {
                WidgetBottleControl(snapshot: snapshot, referenceDate: referenceDate, compact: compact)
            } else if snapshot.trackPumping {
                WidgetPumpControl(snapshot: snapshot, referenceDate: referenceDate, compact: compact)
            }
        }
    }
}

/// Compact horizontal summary strip of today's totals for sleep + enabled quick trackers.
struct WidgetTodaySummaryStrip: View {
    let snapshot: BabySleepSnapshot
    var includeSleep: Bool = true

    var body: some View {
        HStack(spacing: 10) {
            if includeSleep {
                HStack(spacing: 4) {
                    Image(systemName: "bed.double.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(snapshot.accentColor.color)
                    Text(WidgetTimeFormatting.shortDuration(snapshot.todaySleepSeconds))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SlumberWidgetTheme.softCream)
                }
            }

            if snapshot.trackDiapers {
                HStack(spacing: 3) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(SlumberWidgetTheme.wet)
                    Text("\(snapshot.todayWetDiapers)W·\(snapshot.todayDirtyDiapers)D")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SlumberWidgetTheme.softCream)
                }
            }

            if snapshot.trackNursing {
                HStack(spacing: 3) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(SlumberWidgetTheme.nursing)
                    Text("\(snapshot.todayNursingCount)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SlumberWidgetTheme.softCream)
                }
            }

            if snapshot.trackBottle {
                HStack(spacing: 3) {
                    WidgetBabyBottleIcon(size: 9)
                    Text(snapshot.volumeUnit.format(ml: snapshot.todayBottleMl))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SlumberWidgetTheme.softCream)
                }
            }

            if snapshot.trackPumping {
                HStack(spacing: 3) {
                    Image(systemName: "waterbottle.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(SlumberWidgetTheme.pump)
                    Text(snapshot.volumeUnit.format(ml: snapshot.todayPumpedMl))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SlumberWidgetTheme.softCream)
                }
            }

            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}
