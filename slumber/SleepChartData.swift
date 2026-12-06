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
        case .sevenDays: "7D"
        case .fourteenDays: "14D"
        case .thirtyDays: "30D"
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
        var longestStretchSeconds: TimeInterval = 0

        let sleepEvents = events.filter { $0.type == .sleep }

        for event in sleepEvents {
            let effectiveEnd = min(event.endTime ?? event.pausedAt ?? referenceDate, referenceDate)
            guard effectiveEnd > windowStart, event.startTime < windowEnd else { continue }

            let effectiveDuration = event.duration(at: referenceDate)
            let rawSpan = effectiveEnd.timeIntervalSince(event.startTime)
            guard rawSpan > 0, effectiveDuration > 0 else { continue }

            longestStretchSeconds = max(longestStretchSeconds, effectiveDuration)
            let activeRatio = min(1.0, effectiveDuration / rawSpan)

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
            averageDailyHours: avgTotal,
            averageNightHours: avgNight,
            averageDayHours: avgDay,
            longestStretchHours: longestStretchSeconds / 3600.0,
            daysWithData: daysWithData
        )
    }
}
