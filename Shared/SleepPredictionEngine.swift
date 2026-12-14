import Foundation

/// How a sleep prediction was derived.
enum SleepPredictionSource: String, Sendable {
    /// Derived purely from pediatric age-based wake window & nap baselines.
    case ageBaseline
    /// Blended between age-based baselines and recent logged sleep history.
    case blended
    /// Derived primarily from the baby's own logged sleep history.
    case personalHistory

    var badgeLabel: String {
        switch self {
        case .ageBaseline: String(localized: "Age-based")
        case .blended: String(localized: "Blended")
        case .personalHistory: String(localized: "Learned")
        }
    }
}

/// A projected future sleep block for today's 24-hour rhythm chart.
struct ProjectedSleepBlock: Identifiable, Sendable {
    let id: String
    let day: Date
    let startHour: Double
    let endHour: Double
    let isBedtime: Bool
}

/// Prediction output for the Home screen, Widgets, and Trends chart.
struct SleepPrediction: Sendable {
    enum State: Sendable {
        /// Baby is currently awake; predicts the next nap or bedtime window.
        case nextSleep(
            windowStart: Date,
            windowEnd: Date,
            targetTime: Date,
            expectedDuration: TimeInterval,
            isBedtime: Bool
        )
        /// Baby is currently asleep; predicts when they will likely wake up.
        case expectedWake(
            windowStart: Date,
            windowEnd: Date,
            targetTime: Date,
            isNightSleep: Bool
        )
        /// Last logged sleep ended too long ago to reliably anchor the next sleep window.
        case stale(lastSleepEnd: Date)
    }

    let state: State
    let typicalWakeWindow: TimeInterval
    let typicalNapDuration: TimeInterval
    let source: SleepPredictionSource
    let sampleCount: Int
    let projectedTodayBlocks: [ProjectedSleepBlock]
}

/// Pure, deterministic sleep predictor combining age-based pediatric baselines
/// with recency-weighted personal wake windows and sleep durations.
enum SleepPredictionEngine {
    /// Duration since the last completed sleep after which awake tracking and
    /// next-sleep anchoring are treated as stale (16 hours).
    static let staleAwakeThreshold: TimeInterval = 16 * 3600

    /// Upper sanity cap on completed sleep duration (18 hours) so an accidentally
    /// left-running timer cannot skew learned night sleep averages.
    static let maxCompletedSleepDuration: TimeInterval = 18 * 3600

    /// Returns `true` when `lastSleepEnd` is far enough in the past that showing an
    /// ongoing awake duration or anchoring the next nap window is no longer meaningful.
    static func isAwakeDurationStale(since lastSleepEnd: Date, at referenceDate: Date = .now) -> Bool {
        referenceDate.timeIntervalSince(lastSleepEnd) >= staleAwakeThreshold
    }

    /// Pediatric baseline parameters for a given age in months.
    struct AgeBaseline: Sendable {
        let wakeWindow: TimeInterval
        let wakeWindowSpread: TimeInterval
        let napDuration: TimeInterval
        let napDurationSpread: TimeInterval
        let nightDuration: TimeInterval
        let bedtimeHour: Double

        static func forAge(months: Double) -> AgeBaseline {
            switch months {
            case ..<1:
                // Newborn (0–4 weeks): short wake windows, frequent naps, late bedtime.
                return AgeBaseline(
                    wakeWindow: 50 * 60,
                    wakeWindowSpread: 12 * 60,
                    napDuration: 90 * 60,
                    napDurationSpread: 30 * 60,
                    nightDuration: 8.5 * 3600,
                    bedtimeHour: 21.5
                )
            case 1..<3:
                return AgeBaseline(
                    wakeWindow: 75 * 60,
                    wakeWindowSpread: 15 * 60,
                    napDuration: 75 * 60,
                    napDurationSpread: 25 * 60,
                    nightDuration: 9.5 * 3600,
                    bedtimeHour: 20.5
                )
            case 3..<5:
                return AgeBaseline(
                    wakeWindow: 100 * 60,
                    wakeWindowSpread: 18 * 60,
                    napDuration: 65 * 60,
                    napDurationSpread: 20 * 60,
                    nightDuration: 10.5 * 3600,
                    bedtimeHour: 19.75
                )
            case 5..<7:
                return AgeBaseline(
                    wakeWindow: 135 * 60,
                    wakeWindowSpread: 20 * 60,
                    napDuration: 65 * 60,
                    napDurationSpread: 20 * 60,
                    nightDuration: 11.0 * 3600,
                    bedtimeHour: 19.5
                )
            case 7..<10:
                return AgeBaseline(
                    wakeWindow: 180 * 60,
                    wakeWindowSpread: 25 * 60,
                    napDuration: 75 * 60,
                    napDurationSpread: 20 * 60,
                    nightDuration: 11.0 * 3600,
                    bedtimeHour: 19.5
                )
            case 10..<13:
                return AgeBaseline(
                    wakeWindow: 210 * 60,
                    wakeWindowSpread: 25 * 60,
                    napDuration: 75 * 60,
                    napDurationSpread: 20 * 60,
                    nightDuration: 11.0 * 3600,
                    bedtimeHour: 19.5
                )
            case 13..<18:
                return AgeBaseline(
                    wakeWindow: 285 * 60,
                    wakeWindowSpread: 30 * 60,
                    napDuration: 95 * 60,
                    napDurationSpread: 25 * 60,
                    nightDuration: 11.0 * 3600,
                    bedtimeHour: 19.5
                )
            default:
                return AgeBaseline(
                    wakeWindow: 345 * 60,
                    wakeWindowSpread: 30 * 60,
                    napDuration: 90 * 60,
                    napDurationSpread: 25 * 60,
                    nightDuration: 11.0 * 3600,
                    bedtimeHour: 19.75
                )
            }
        }
    }

    private enum WakeBucket {
        case morning    // 05:00 - 11:00
        case midday     // 11:00 - 15:00
        case afternoon  // 15:00 - 20:00
        case night      // 20:00 - 05:00

        static func from(date: Date, calendar: Calendar) -> WakeBucket {
            let hour = calendar.component(.hour, from: date)
            switch hour {
            case 5..<11: return .morning
            case 11..<15: return .midday
            case 15..<20: return .afternoon
            default: return .night
            }
        }
    }

    private struct WeightedSample {
        let value: TimeInterval
        let weight: Double
    }

    /// Generates a sleep prediction from historical `TrackingEvent` records and an optional baby `birthDate`.
    /// Returns `nil` when neither `birthDate` is set nor enough completed sleep history exists.
    static func predict(
        from events: [TrackingEvent],
        birthDate: Date?,
        referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> SleepPrediction? {
        let sleepEvents = events
            .filter { $0.type == .sleep }
            .sorted { $0.startTime < $1.startTime }

        let activeSleep = sleepEvents.last { $0.isActive }
        let latestCompletedSleepEnd = sleepEvents
            .compactMap(\.endTime)
            .filter { $0 <= referenceDate }
            .max()
        let lookbackStart = calendar.date(byAdding: .day, value: -14, to: referenceDate) ?? referenceDate
        let completedSleeps = sleepEvents.filter { event in
            guard let endTime = event.endTime else { return false }
            let duration = event.duration(at: referenceDate)
            return endTime >= lookbackStart
                && endTime <= referenceDate
                && duration >= 5 * 60
                && duration <= maxCompletedSleepDuration
        }

        // Extract valid wake windows between consecutive completed sleeps (15m to 12h).
        var allWakeWindows: [WeightedSample] = []
        var bucketedWakeWindows: [WakeBucket: [WeightedSample]] = [:]

        if completedSleeps.count >= 2 {
            for index in 1..<completedSleeps.count {
                let previous = completedSleeps[index - 1]
                let next = completedSleeps[index]
                guard let prevEnd = previous.endTime else { continue }
                let gap = next.startTime.timeIntervalSince(prevEnd)
                guard gap >= 15 * 60, gap <= 12 * 3600 else { continue }

                let weight = recencyWeight(for: prevEnd, relativeTo: referenceDate)
                let sample = WeightedSample(value: gap, weight: weight)
                allWakeWindows.append(sample)

                let bucket = WakeBucket.from(date: prevEnd, calendar: calendar)
                bucketedWakeWindows[bucket, default: []].append(sample)
            }
        }

        // Extract daytime nap durations vs. nighttime sleep durations.
        var napDurations: [WeightedSample] = []
        var nightDurations: [WeightedSample] = []

        for event in completedSleeps {
            let netDuration = event.duration(at: referenceDate)
            let weight = recencyWeight(for: event.startTime, relativeTo: referenceDate)
            if isNightSleepStart(event.startTime, duration: netDuration, calendar: calendar) {
                // Anchor night sleep duration to wall-clock span (bedtime to morning wake)
                // so middle-of-the-night pauses don't pull the learned wake time earlier.
                let wallClockSpan = event.endTime.map { max(0, $0.timeIntervalSince(event.startTime)) } ?? netDuration
                nightDurations.append(WeightedSample(value: wallClockSpan, weight: weight))
            } else {
                napDurations.append(WeightedSample(value: netDuration, weight: weight))
            }
        }

        let ageBaseline = birthDate.map {
            AgeBaseline.forAge(months: BabyProfileStore.ageInMonths(from: $0, at: referenceDate))
        }

        let wakeSampleCount = allWakeWindows.count
        let minimumHistoryWithoutBirthDate = 3

        if ageBaseline == nil && wakeSampleCount < minimumHistoryWithoutBirthDate {
            return nil
        }

        // Determine prediction source.
        let source: SleepPredictionSource
        let historyWeight: Double
        if let _ = ageBaseline {
            if wakeSampleCount == 0 {
                source = .ageBaseline
                historyWeight = 0
            } else if wakeSampleCount < 8 {
                source = .blended
                historyWeight = Double(wakeSampleCount) / 8.0
            } else {
                source = .personalHistory
                historyWeight = 0.85
            }
        } else {
            source = .personalHistory
            historyWeight = 1.0
        }

        // Compute typical nap & night durations.
        let typicalNap = blendedEstimate(
            samples: napDurations,
            prior: ageBaseline?.napDuration ?? 70 * 60,
            priorSpread: ageBaseline?.napDurationSpread ?? 20 * 60,
            historyWeight: napDurations.isEmpty ? 0 : historyWeight
        )

        let typicalNight = blendedEstimate(
            samples: nightDurations,
            prior: ageBaseline?.nightDuration ?? 10.5 * 3600,
            priorSpread: 60 * 60,
            historyWeight: nightDurations.isEmpty ? 0 : historyWeight
        )

        // Compute typical overall wake window for display.
        let overallWake = blendedEstimate(
            samples: allWakeWindows,
            prior: ageBaseline?.wakeWindow ?? 120 * 60,
            priorSpread: ageBaseline?.wakeWindowSpread ?? 20 * 60,
            historyWeight: allWakeWindows.isEmpty ? 0 : historyWeight
        )

        let bedtimeHour = ageBaseline?.bedtimeHour ?? 19.75

        // Build primary prediction state.
        let state: SleepPrediction.State
        let projectionAnchorEnd: Date?

        if let activeSleep {
            let isNight = isNightSleepStart(
                activeSleep.startTime,
                duration: activeSleep.duration(at: referenceDate),
                calendar: calendar
            )
            let expected = isNight ? typicalNight : typicalNap
            let anchorStart = isNight ? activeSleep.startTime : activeSleep.effectiveTimerStartDate
            let target = anchorStart.addingTimeInterval(expected.value)
            let clampedTarget = max(referenceDate.addingTimeInterval(5 * 60), target)
            let windowStart = max(referenceDate, clampedTarget.addingTimeInterval(-expected.spread))
            let windowEnd = clampedTarget.addingTimeInterval(expected.spread)

            state = .expectedWake(
                windowStart: windowStart,
                windowEnd: windowEnd,
                targetTime: clampedTarget,
                isNightSleep: isNight
            )
            projectionAnchorEnd = clampedTarget
        } else if let latestEnd = latestCompletedSleepEnd,
                  isAwakeDurationStale(since: latestEnd, at: referenceDate) {
            state = .stale(lastSleepEnd: latestEnd)
            projectionAnchorEnd = nil
        } else {
            let lastWake = completedSleeps.last?.endTime ?? latestCompletedSleepEnd ?? referenceDate
            let bucket = WakeBucket.from(date: lastWake, calendar: calendar)
            let bucketSamples = (bucketedWakeWindows[bucket]?.count ?? 0) >= 2
                ? bucketedWakeWindows[bucket]!
                : allWakeWindows

            let wakeEstimate = blendedEstimate(
                samples: bucketSamples,
                prior: ageBaseline?.wakeWindow ?? overallWake.value,
                priorSpread: ageBaseline?.wakeWindowSpread ?? 20 * 60,
                historyWeight: bucketSamples.isEmpty ? 0 : historyWeight
            )

            let target = lastWake.addingTimeInterval(wakeEstimate.value)
            let windowStart = target.addingTimeInterval(-wakeEstimate.spread)
            let windowEnd = target.addingTimeInterval(wakeEstimate.spread)
            let isBedtime = isLikelyBedtime(target, bedtimeHour: bedtimeHour, calendar: calendar)

            state = .nextSleep(
                windowStart: windowStart,
                windowEnd: windowEnd,
                targetTime: target,
                expectedDuration: isBedtime ? typicalNight.value : typicalNap.value,
                isBedtime: isBedtime
            )
            projectionAnchorEnd = max(referenceDate, target).addingTimeInterval(
                isBedtime ? typicalNight.value : typicalNap.value
            )
        }

        // Build projected remaining sleep blocks for today's 24h rhythm chart.
        let projectedTodayBlocks: [ProjectedSleepBlock]
        if let projectionAnchorEnd {
            projectedTodayBlocks = buildProjectedBlocksForToday(
                activeSleep: activeSleep,
                lastWake: completedSleeps.last?.endTime ?? latestCompletedSleepEnd,
                firstProjectedWake: projectionAnchorEnd,
                wakeWindow: overallWake.value,
                napDuration: typicalNap.value,
                nightDuration: typicalNight.value,
                bedtimeHour: bedtimeHour,
                referenceDate: referenceDate,
                calendar: calendar
            )
        } else {
            projectedTodayBlocks = []
        }

        return SleepPrediction(
            state: state,
            typicalWakeWindow: overallWake.value,
            typicalNapDuration: typicalNap.value,
            source: source,
            sampleCount: wakeSampleCount,
            projectedTodayBlocks: projectedTodayBlocks
        )
    }

    // MARK: - Helpers

    private static func recencyWeight(for date: Date, relativeTo referenceDate: Date) -> Double {
        let daysAgo = max(0, referenceDate.timeIntervalSince(date) / 86_400)
        // Exponential decay with a ~5-day half-life so recent days count most.
        return exp(-daysAgo / 5.0)
    }

    private static func blendedEstimate(
        samples: [WeightedSample],
        prior: TimeInterval,
        priorSpread: TimeInterval,
        historyWeight: Double
    ) -> (value: TimeInterval, spread: TimeInterval) {
        guard !samples.isEmpty, historyWeight > 0 else {
            return (prior, priorSpread)
        }

        let totalWeight = samples.reduce(0) { $0 + $1.weight }
        guard totalWeight > 0 else {
            return (prior, priorSpread)
        }

        let weightedMean = samples.reduce(0) { $0 + $1.value * $1.weight } / totalWeight
        let variance = samples.reduce(0) { $0 + pow($1.value - weightedMean, 2) * $1.weight } / totalWeight
        let stdDev = sqrt(variance)

        let blendedValue = prior * (1 - historyWeight) + weightedMean * historyWeight
        let measuredSpread = max(10 * 60, min(45 * 60, stdDev * 0.75))
        let blendedSpread = priorSpread * (1 - historyWeight) + measuredSpread * historyWeight

        return (blendedValue, blendedSpread)
    }

    private static func isNightSleepStart(
        _ startDate: Date,
        duration: TimeInterval,
        calendar: Calendar
    ) -> Bool {
        let hour = calendar.component(.hour, from: startDate)
        return hour >= 18 || hour < 6 || duration >= 4.5 * 3600
    }

    private static func isLikelyBedtime(
        _ date: Date,
        bedtimeHour: Double,
        calendar: Calendar
    ) -> Bool {
        let hour = Double(calendar.component(.hour, from: date))
            + Double(calendar.component(.minute, from: date)) / 60.0
        return hour >= (bedtimeHour - 1.25) || hour < 5.0
    }

    private static func buildProjectedBlocksForToday(
        activeSleep: TrackingEvent?,
        lastWake: Date?,
        firstProjectedWake: Date,
        wakeWindow: TimeInterval,
        napDuration: TimeInterval,
        nightDuration: TimeInterval,
        bedtimeHour: Double,
        referenceDate: Date,
        calendar: Calendar
    ) -> [ProjectedSleepBlock] {
        let todayStart = calendar.startOfDay(for: referenceDate)
        guard let tomorrowStart = calendar.date(byAdding: .day, value: 1, to: todayStart) else {
            return []
        }

        var blocks: [ProjectedSleepBlock] = []
        var cursorWake: Date

        if activeSleep != nil {
            // Active sleep itself is already rendered by SleepRhythmBlock; project subsequent sleeps after it wakes.
            cursorWake = firstProjectedWake
        } else {
            guard let lastWake else { return [] }
            let nextStart = max(referenceDate, lastWake.addingTimeInterval(wakeWindow))
            guard nextStart < tomorrowStart else { return [] }

            let isBedtime = isLikelyBedtime(nextStart, bedtimeHour: bedtimeHour, calendar: calendar)
            let duration = isBedtime ? nightDuration : napDuration
            let nextEnd = min(tomorrowStart, nextStart.addingTimeInterval(duration))

            if nextEnd > nextStart {
                blocks.append(
                    ProjectedSleepBlock(
                        id: "proj-0",
                        day: todayStart,
                        startHour: nextStart.timeIntervalSince(todayStart) / 3600.0,
                        endHour: nextEnd.timeIntervalSince(todayStart) / 3600.0,
                        isBedtime: isBedtime
                    )
                )
            }
            if isBedtime { return blocks }
            cursorWake = nextStart.addingTimeInterval(duration)
        }

        // Chain up to 4 more naps/bedtime for the rest of today.
        for index in 1...4 {
            let nextStart = cursorWake.addingTimeInterval(wakeWindow)
            guard nextStart < tomorrowStart else { break }

            let isBedtime = isLikelyBedtime(nextStart, bedtimeHour: bedtimeHour, calendar: calendar)
            let duration = isBedtime ? nightDuration : napDuration
            let nextEnd = min(tomorrowStart, nextStart.addingTimeInterval(duration))

            if nextEnd > nextStart {
                blocks.append(
                    ProjectedSleepBlock(
                        id: "proj-\(index)",
                        day: todayStart,
                        startHour: nextStart.timeIntervalSince(todayStart) / 3600.0,
                        endHour: nextEnd.timeIntervalSince(todayStart) / 3600.0,
                        isBedtime: isBedtime
                    )
                )
            }

            if isBedtime { break }
            cursorWake = nextStart.addingTimeInterval(duration)
        }

        return blocks
    }
}
