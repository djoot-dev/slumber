import Charts
import Foundation

/// Time window options for historical sleep charts.
enum SleepPeriodRange: Int, CaseIterable, Identifiable {
    case sevenDays = 7
    case fourteenDays = 14
    case thirtyDays = 30

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .sevenDays: String(localized: "7D")
        case .fourteenDays: String(localized: "14D")
        case .thirtyDays: String(localized: "30D")
        }
    }
}

/// Categorizes sleep into daytime naps vs. nighttime sleep for stacked charts.
enum SleepTimeOfDay: String, CaseIterable, Plottable {
    case night = "Night"
    case day = "Day"
}

/// Aggregated sleep totals for a single calendar day.
struct DailySleepTotal: Identifiable {
    let day: Date
    let nightHours: Double
    let dayHours: Double
    let sessionCount: Int

    var id: Date { day }
    var totalHours: Double { nightHours + dayHours }
}

/// A single stacked bar segment (either Night or Day) for a calendar day.
struct DailySleepSegment: Identifiable {
    let day: Date
    let category: SleepTimeOfDay
    let hours: Double

    var id: String { "\(day.timeIntervalSince1970)-\(category.rawValue)" }
}

/// A single continuous sleep block clamped to one calendar day, in hours `0...24`.
struct SleepRhythmBlock: Identifiable {
    let id: String
    let eventID: UUID
    let day: Date
    let startHour: Double
    let endHour: Double
    let isActive: Bool
    let isPaused: Bool
}

/// Complete precomputed dataset for `TrendsView`.
struct SleepTrendsSummary {
    let dailyTotals: [DailySleepTotal]
    let dailySegments: [DailySleepSegment]
    let rhythmBlocks: [SleepRhythmBlock]
    let rhythmGaps: [SleepRhythmBlock]
    let averageDailyHours: Double
    let averageNightHours: Double
    let averageDayHours: Double
    let longestStretchHours: Double
    let daysWithData: Int

    var hasAnyData: Bool {
        daysWithData > 0
    }
}

/// Pure helper that transforms `TrackingEvent` records into day-clamped Swift Charts models.
enum SleepChartDataBuilder {
    /// Builds chart data for the trailing `range` days ending on `referenceDate`.
    static func build(
        from events: [TrackingEvent],
        range: SleepPeriodRange,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> SleepTrendsSummary {
        let todayStart = calendar.startOfDay(for: referenceDate)
        guard let windowStart = calendar.date(byAdding: .day, value: -(range.rawValue - 1), to: todayStart),
              let windowEnd = calendar.date(byAdding: .day, value: 1, to: todayStart)
        else {
            return SleepTrendsSummary(
                dailyTotals: [],
                dailySegments: [],
                rhythmBlocks: [],
                rhythmGaps: [],
                averageDailyHours: 0,
                averageNightHours: 0,
                averageDayHours: 0,
                longestStretchHours: 0,
                daysWithData: 0
            )
        }

        // Initialize ordered buckets for every day in the window so empty days still appear on the axis.
        var orderedDays: [Date] = []
        var nightSecondsByDay: [Date: TimeInterval] = [:]
        var daySecondsByDay: [Date: TimeInterval] = [:]
        var sessionIDsByDay: [Date: Set<UUID>] = [:]

        for offset in 0..<range.rawValue {
            if let day = calendar.date(byAdding: .day, value: offset, to: windowStart) {
                orderedDays.append(day)
                nightSecondsByDay[day] = 0
                daySecondsByDay[day] = 0
                sessionIDsByDay[day] = []
            }
        }

        var rhythmBlocks: [SleepRhythmBlock] = []
        var rhythmGaps: [SleepRhythmBlock] = []
        var longestStretchSeconds: TimeInterval = 0

        let sleepEvents = events.filter { $0.type == .sleep }

        for event in sleepEvents {
            let effectiveEnd = min(event.endTime ?? event.pausedAt ?? referenceDate, referenceDate)
            guard effectiveEnd > windowStart, event.startTime < windowEnd else { continue }

            let effectiveDuration = event.duration(at: referenceDate)
            let rawSpan = effectiveEnd.timeIntervalSince(event.startTime)
            guard rawSpan > 0, effectiveDuration > 0 else { continue }

            longestStretchSeconds = max(longestStretchSeconds, effectiveDuration)
            let pauseIntervals = event.pauseIntervals
            let hasExactIntervals = !pauseIntervals.isEmpty
            let activeRatio = min(1.0, effectiveDuration / rawSpan)

            if hasExactIntervals {
                let asleepSegments = event.asleepSegments(at: referenceDate)
                for (segmentIndex, segment) in asleepSegments.enumerated() {
                    let segEnd = min(segment.end, referenceDate)
                    guard segEnd > windowStart, segment.start < windowEnd, segEnd > segment.start else { continue }

                    let firstDay = max(windowStart, calendar.startOfDay(for: segment.start))
                    let lastDay = min(todayStart, calendar.startOfDay(for: segEnd))
                    var cursorDay = firstDay
                    while cursorDay <= lastDay {
                        guard let nextDay = calendar.date(byAdding: .day, value: 1, to: cursorDay) else { break }
                        let clampedStart = max(segment.start, cursorDay)
                        let clampedEnd = min(segEnd, nextDay)
                        let overlap = clampedEnd.timeIntervalSince(clampedStart)
                        if overlap > 0 {
                            sessionIDsByDay[cursorDay, default: []].insert(event.id)
                            let startHour = clampedStart.timeIntervalSince(cursorDay) / 3600.0
                            let endHour = clampedEnd.timeIntervalSince(cursorDay) / 3600.0
                            rhythmBlocks.append(
                                SleepRhythmBlock(
                                    id: "\(event.id.uuidString)-s\(segmentIndex)-\(cursorDay.timeIntervalSince1970)",
                                    eventID: event.id,
                                    day: cursorDay,
                                    startHour: max(0, min(24, startHour)),
                                    endHour: max(0, min(24, endHour)),
                                    isActive: event.isActive,
                                    isPaused: false
                                )
                            )
                            let morningBoundary = cursorDay.addingTimeInterval(7 * 3600)
                            let eveningBoundary = cursorDay.addingTimeInterval(19 * 3600)
                            let earlyNight = max(0, min(clampedEnd, morningBoundary).timeIntervalSince(clampedStart))
                            let daytime = max(0, min(clampedEnd, eveningBoundary).timeIntervalSince(max(clampedStart, morningBoundary)))
                            let lateNight = max(0, clampedEnd.timeIntervalSince(max(clampedStart, eveningBoundary)))
                            nightSecondsByDay[cursorDay, default: 0] += earlyNight + lateNight
                            daySecondsByDay[cursorDay, default: 0] += daytime
                        }
                        cursorDay = nextDay
                    }
                }

                for (gapIndex, gap) in pauseIntervals.enumerated() {
                    let gapStart = max(event.startTime, gap.start)
                    let gapEnd = min(effectiveEnd, gap.end)
                    guard gapEnd > windowStart, gapStart < windowEnd, gapEnd > gapStart else { continue }

                    let firstDay = max(windowStart, calendar.startOfDay(for: gapStart))
                    let lastDay = min(todayStart, calendar.startOfDay(for: gapEnd))
                    var cursorDay = firstDay
                    while cursorDay <= lastDay {
                        guard let nextDay = calendar.date(byAdding: .day, value: 1, to: cursorDay) else { break }
                        let clampedStart = max(gapStart, cursorDay)
                        let clampedEnd = min(gapEnd, nextDay)
                        if clampedEnd > clampedStart {
                            let startHour = clampedStart.timeIntervalSince(cursorDay) / 3600.0
                            let endHour = clampedEnd.timeIntervalSince(cursorDay) / 3600.0
                            rhythmGaps.append(
                                SleepRhythmBlock(
                                    id: "\(event.id.uuidString)-g\(gapIndex)-\(cursorDay.timeIntervalSince1970)",
                                    eventID: event.id,
                                    day: cursorDay,
                                    startHour: max(0, min(24, startHour)),
                                    endHour: max(0, min(24, endHour)),
                                    isActive: event.isActive,
                                    isPaused: true
                                )
                            )
                        }
                        cursorDay = nextDay
                    }
                }
            } else {
                let firstDay = max(windowStart, calendar.startOfDay(for: event.startTime))
                let lastDay = min(todayStart, calendar.startOfDay(for: effectiveEnd))

                var cursorDay = firstDay
                while cursorDay <= lastDay {
                    guard let nextDay = calendar.date(byAdding: .day, value: 1, to: cursorDay) else { break }

                    let clampedStart = max(event.startTime, cursorDay)
                    let clampedEnd = min(effectiveEnd, nextDay)
                    let overlap = clampedEnd.timeIntervalSince(clampedStart)

                    if overlap > 0 {
                        sessionIDsByDay[cursorDay, default: []].insert(event.id)

                        let startHour = clampedStart.timeIntervalSince(cursorDay) / 3600.0
                        let endHour = clampedEnd.timeIntervalSince(cursorDay) / 3600.0
                        rhythmBlocks.append(
                            SleepRhythmBlock(
                                id: "\(event.id.uuidString)-\(cursorDay.timeIntervalSince1970)",
                                eventID: event.id,
                                day: cursorDay,
                                startHour: max(0, min(24, startHour)),
                                endHour: max(0, min(24, endHour)),
                                isActive: event.isActive,
                                isPaused: event.isPaused
                            )
                        )

                        // Split the day into Night [00:00–07:00), Day [07:00–19:00), Night [19:00–24:00).
                        let morningBoundary = cursorDay.addingTimeInterval(7 * 3600)
                        let eveningBoundary = cursorDay.addingTimeInterval(19 * 3600)

                        let earlyNight = max(0, min(clampedEnd, morningBoundary).timeIntervalSince(clampedStart))
                        let daytime = max(0, min(clampedEnd, eveningBoundary).timeIntervalSince(max(clampedStart, morningBoundary)))
                        let lateNight = max(0, clampedEnd.timeIntervalSince(max(clampedStart, eveningBoundary)))

                        nightSecondsByDay[cursorDay, default: 0] += (earlyNight + lateNight) * activeRatio
                        daySecondsByDay[cursorDay, default: 0] += daytime * activeRatio
                    }

                    cursorDay = nextDay
                }
            }
        }

        let dailyTotals: [DailySleepTotal] = orderedDays.map { day in
            let nightHours = (nightSecondsByDay[day] ?? 0) / 3600.0
            let dayHours = (daySecondsByDay[day] ?? 0) / 3600.0
            let count = sessionIDsByDay[day]?.count ?? 0
            return DailySleepTotal(
                day: day,
                nightHours: nightHours,
                dayHours: dayHours,
                sessionCount: count
            )
        }

        let dailySegments: [DailySleepSegment] = dailyTotals.flatMap { total in
            [
                DailySleepSegment(day: total.day, category: .night, hours: total.nightHours),
                DailySleepSegment(day: total.day, category: .day, hours: total.dayHours),
            ]
        }

        let populatedDays = dailyTotals.filter { $0.totalHours > 0 }
        let daysWithData = populatedDays.count
        let avgTotal = daysWithData > 0
            ? populatedDays.reduce(0) { $0 + $1.totalHours } / Double(daysWithData)
            : 0
        let avgNight = daysWithData > 0
            ? populatedDays.reduce(0) { $0 + $1.nightHours } / Double(daysWithData)
            : 0
        let avgDay = daysWithData > 0
            ? populatedDays.reduce(0) { $0 + $1.dayHours } / Double(daysWithData)
            : 0

        return SleepTrendsSummary(
            dailyTotals: dailyTotals,
            dailySegments: dailySegments,
            rhythmBlocks: rhythmBlocks,
            rhythmGaps: rhythmGaps,
            averageDailyHours: avgTotal,
            averageNightHours: avgNight,
            averageDayHours: avgDay,
            longestStretchHours: longestStretchSeconds / 3600.0,
            daysWithData: daysWithData
        )
    }
}

// MARK: - Feed Correlation Markers (24-Hour Rhythm)

/// Distinguishes bottle vs. nursing markers plotted on the 24-hour sleep rhythm chart.
enum FeedRhythmKind: String, CaseIterable, Plottable {
    case bottle = "Bottle"
    case nursing = "Nursing"
}

/// A single feeding timestamp positioned on the 24-hour rhythm chart (`day` + `hour` in `0...24`).
struct FeedRhythmMarker: Identifiable {
    let id: UUID
    let day: Date
    let hour: Double
    let kind: FeedRhythmKind
    let volumeMl: Int?
    let nursingSide: NursingSide?
}

// MARK: - Daily Bottle & Pump Volume Trends

/// Aggregated feeding or pumping volume for a single calendar day (canonical milliliters).
struct DailyVolumeTotal: Identifiable {
    let day: Date
    let totalMl: Int
    let sessionCount: Int
    let leftMl: Int
    let rightMl: Int

    var id: Date { day }
}

/// Complete precomputed volume dataset for either Bottle or Pumping trends.
struct VolumeTrendsSummary {
    let dailyTotals: [DailyVolumeTotal]
    let averageDailyMl: Double
    let averageSessionsPerDay: Double
    let averagePerSessionMl: Double
    let averageLeftMl: Double
    let averageRightMl: Double
    let totalMl: Int
    let totalSessions: Int
    let daysWithData: Int

    var hasAnyData: Bool {
        daysWithData > 0
    }
}

// MARK: - Daily Diaper Trends

/// Stacked bar categories for daily diaper counts.
enum DiaperChartCategory: String, CaseIterable, Plottable {
    case wet = "Wet"
    case both = "Both"
    case dirty = "Dirty"
}

/// Aggregated diaper counts for a single calendar day.
struct DailyDiaperTotal: Identifiable {
    let day: Date
    let wetCount: Int
    let bothCount: Int
    let dirtyCount: Int

    var id: Date { day }
    var totalCount: Int { wetCount + bothCount + dirtyCount }
    /// Total wet diapers (wet-only + wet & dirty), matching pediatric wet-diaper checks.
    var totalWetCount: Int { wetCount + bothCount }
    /// Total dirty diapers (dirty-only + wet & dirty).
    var totalDirtyCount: Int { dirtyCount + bothCount }
}

/// A single stacked bar segment for a calendar day's diaper counts.
struct DailyDiaperSegment: Identifiable {
    let day: Date
    let category: DiaperChartCategory
    let count: Int

    var id: String { "\(day.timeIntervalSince1970)-\(category.rawValue)" }
}

/// Complete precomputed diaper dataset for `TrendsView`.
struct DiaperTrendsSummary {
    let dailyTotals: [DailyDiaperTotal]
    let dailySegments: [DailyDiaperSegment]
    let averageDailyTotal: Double
    let averageDailyWet: Double
    let averageDailyDirty: Double
    let todayTotalCount: Int
    let todayWetCount: Int
    let daysWithData: Int

    var hasAnyData: Bool {
        daysWithData > 0
    }
}

/// Pure helpers that transform bottle, pump, nursing, and diaper `TrackingEvent` records into Swift Charts models.
enum TrendsChartDataBuilder {
    /// Builds daily bottle volume totals for the trailing `range` days ending on `referenceDate`.
    static func buildBottle(
        from events: [TrackingEvent],
        range: SleepPeriodRange,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> VolumeTrendsSummary {
        buildVolume(
            from: events,
            eventType: .bottle,
            range: range,
            referenceDate: referenceDate,
            calendar: calendar
        )
    }

    /// Builds daily pumping volume totals for the trailing `range` days ending on `referenceDate`.
    static func buildPump(
        from events: [TrackingEvent],
        range: SleepPeriodRange,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> VolumeTrendsSummary {
        buildVolume(
            from: events,
            eventType: .pump,
            range: range,
            referenceDate: referenceDate,
            calendar: calendar
        )
    }

    private static func buildVolume(
        from events: [TrackingEvent],
        eventType: EventType,
        range: SleepPeriodRange,
        referenceDate: Date,
        calendar: Calendar
    ) -> VolumeTrendsSummary {
        guard let window = dateWindow(range: range, referenceDate: referenceDate, calendar: calendar) else {
            return VolumeTrendsSummary(
                dailyTotals: [],
                averageDailyMl: 0,
                averageSessionsPerDay: 0,
                averagePerSessionMl: 0,
                averageLeftMl: 0,
                averageRightMl: 0,
                totalMl: 0,
                totalSessions: 0,
                daysWithData: 0
            )
        }

        var mlByDay: [Date: Int] = [:]
        var countByDay: [Date: Int] = [:]
        var leftMlByDay: [Date: Int] = [:]
        var rightMlByDay: [Date: Int] = [:]

        for day in window.orderedDays {
            mlByDay[day] = 0
            countByDay[day] = 0
            leftMlByDay[day] = 0
            rightMlByDay[day] = 0
        }

        for event in events where event.type == eventType {
            guard event.startTime >= window.start, event.startTime < window.end else { continue }
            let day = calendar.startOfDay(for: event.startTime)

            switch eventType {
            case .bottle:
                let ml = max(0, event.bottleMl ?? 0)
                mlByDay[day, default: 0] += ml
                countByDay[day, default: 0] += 1
            case .pump:
                // Only count pump sessions that have recorded volume output (or are completed).
                guard let totalPumpMl = event.pumpTotalMl, totalPumpMl > 0 else { continue }
                mlByDay[day, default: 0] += totalPumpMl
                leftMlByDay[day, default: 0] += max(0, event.pumpLeftMl ?? 0)
                rightMlByDay[day, default: 0] += max(0, event.pumpRightMl ?? 0)
                countByDay[day, default: 0] += 1
            default:
                continue
            }
        }

        let dailyTotals: [DailyVolumeTotal] = window.orderedDays.map { day in
            DailyVolumeTotal(
                day: day,
                totalMl: mlByDay[day] ?? 0,
                sessionCount: countByDay[day] ?? 0,
                leftMl: leftMlByDay[day] ?? 0,
                rightMl: rightMlByDay[day] ?? 0
            )
        }

        let populatedDays = dailyTotals.filter { $0.totalMl > 0 || $0.sessionCount > 0 }
        let daysWithData = populatedDays.count
        let totalMl = populatedDays.reduce(0) { $0 + $1.totalMl }
        let totalSessions = populatedDays.reduce(0) { $0 + $1.sessionCount }
        let totalLeft = populatedDays.reduce(0) { $0 + $1.leftMl }
        let totalRight = populatedDays.reduce(0) { $0 + $1.rightMl }

        let avgDailyMl = daysWithData > 0 ? Double(totalMl) / Double(daysWithData) : 0
        let avgSessions = daysWithData > 0 ? Double(totalSessions) / Double(daysWithData) : 0
        let avgPerSession = totalSessions > 0 ? Double(totalMl) / Double(totalSessions) : 0
        let avgLeft = totalSessions > 0 ? Double(totalLeft) / Double(totalSessions) : 0
        let avgRight = totalSessions > 0 ? Double(totalRight) / Double(totalSessions) : 0

        return VolumeTrendsSummary(
            dailyTotals: dailyTotals,
            averageDailyMl: avgDailyMl,
            averageSessionsPerDay: avgSessions,
            averagePerSessionMl: avgPerSession,
            averageLeftMl: avgLeft,
            averageRightMl: avgRight,
            totalMl: totalMl,
            totalSessions: totalSessions,
            daysWithData: daysWithData
        )
    }

    /// Builds daily diaper counts (wet, both, dirty) for the trailing `range` days ending on `referenceDate`.
    static func buildDiapers(
        from events: [TrackingEvent],
        range: SleepPeriodRange,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> DiaperTrendsSummary {
        guard let window = dateWindow(range: range, referenceDate: referenceDate, calendar: calendar) else {
            return DiaperTrendsSummary(
                dailyTotals: [],
                dailySegments: [],
                averageDailyTotal: 0,
                averageDailyWet: 0,
                averageDailyDirty: 0,
                todayTotalCount: 0,
                todayWetCount: 0,
                daysWithData: 0
            )
        }

        var wetByDay: [Date: Int] = [:]
        var bothByDay: [Date: Int] = [:]
        var dirtyByDay: [Date: Int] = [:]

        for day in window.orderedDays {
            wetByDay[day] = 0
            bothByDay[day] = 0
            dirtyByDay[day] = 0
        }

        for event in events where event.type == .diaper {
            guard event.startTime >= window.start, event.startTime < window.end else { continue }
            let day = calendar.startOfDay(for: event.startTime)
            switch event.diaperKind ?? .wet {
            case .wet:
                wetByDay[day, default: 0] += 1
            case .both:
                bothByDay[day, default: 0] += 1
            case .dirty:
                dirtyByDay[day, default: 0] += 1
            }
        }

        let dailyTotals: [DailyDiaperTotal] = window.orderedDays.map { day in
            DailyDiaperTotal(
                day: day,
                wetCount: wetByDay[day] ?? 0,
                bothCount: bothByDay[day] ?? 0,
                dirtyCount: dirtyByDay[day] ?? 0
            )
        }

        let dailySegments: [DailyDiaperSegment] = dailyTotals.flatMap { total in
            [
                DailyDiaperSegment(day: total.day, category: .wet, count: total.wetCount),
                DailyDiaperSegment(day: total.day, category: .both, count: total.bothCount),
                DailyDiaperSegment(day: total.day, category: .dirty, count: total.dirtyCount),
            ]
        }

        let populatedDays = dailyTotals.filter { $0.totalCount > 0 }
        let daysWithData = populatedDays.count
        let avgTotal = daysWithData > 0
            ? Double(populatedDays.reduce(0) { $0 + $1.totalCount }) / Double(daysWithData)
            : 0
        let avgWet = daysWithData > 0
            ? Double(populatedDays.reduce(0) { $0 + $1.totalWetCount }) / Double(daysWithData)
            : 0
        let avgDirty = daysWithData > 0
            ? Double(populatedDays.reduce(0) { $0 + $1.totalDirtyCount }) / Double(daysWithData)
            : 0

        let todayTotal = dailyTotals.last
        return DiaperTrendsSummary(
            dailyTotals: dailyTotals,
            dailySegments: dailySegments,
            averageDailyTotal: avgTotal,
            averageDailyWet: avgWet,
            averageDailyDirty: avgDirty,
            todayTotalCount: todayTotal?.totalCount ?? 0,
            todayWetCount: todayTotal?.totalWetCount ?? 0,
            daysWithData: daysWithData
        )
    }

    /// Builds bottle and/or nursing dot markers for the 24-hour rhythm chart.
    static func buildFeedRhythmMarkers(
        from events: [TrackingEvent],
        range: SleepPeriodRange,
        includeBottle: Bool,
        includeNursing: Bool,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> [FeedRhythmMarker] {
        guard includeBottle || includeNursing,
              let window = dateWindow(range: range, referenceDate: referenceDate, calendar: calendar) else {
            return []
        }

        var markers: [FeedRhythmMarker] = []
        for event in events {
            guard event.startTime >= window.start, event.startTime < window.end else { continue }
            let kind: FeedRhythmKind
            switch event.type {
            case .bottle where includeBottle:
                kind = .bottle
            case .nursing where includeNursing:
                kind = .nursing
            default:
                continue
            }

            let day = calendar.startOfDay(for: event.startTime)
            let hour = max(0, min(24, event.startTime.timeIntervalSince(day) / 3600.0))
            markers.append(
                FeedRhythmMarker(
                    id: event.id,
                    day: day,
                    hour: hour,
                    kind: kind,
                    volumeMl: event.bottleMl,
                    nursingSide: event.nursingSide
                )
            )
        }

        return markers
    }

    private struct DateWindow {
        let start: Date
        let end: Date
        let orderedDays: [Date]
    }

    private static func dateWindow(
        range: SleepPeriodRange,
        referenceDate: Date,
        calendar: Calendar
    ) -> DateWindow? {
        let todayStart = calendar.startOfDay(for: referenceDate)
        guard let windowStart = calendar.date(byAdding: .day, value: -(range.rawValue - 1), to: todayStart),
              let windowEnd = calendar.date(byAdding: .day, value: 1, to: todayStart)
        else {
            return nil
        }

        var orderedDays: [Date] = []
        orderedDays.reserveCapacity(range.rawValue)
        for offset in 0..<range.rawValue {
            if let day = calendar.date(byAdding: .day, value: offset, to: windowStart) {
                orderedDays.append(day)
            }
        }
        return DateWindow(start: windowStart, end: windowEnd, orderedDays: orderedDays)
    }
}
