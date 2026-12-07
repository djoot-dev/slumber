import Charts
import SwiftData
import SwiftUI

/// Visualizes multi-day sleep patterns with Swift Charts (daily totals + 24-hour rhythm).
struct TrendsView: View {
    @Query(sort: [
        SortDescriptor(\Baby.sortOrder, order: .forward),
        SortDescriptor(\Baby.createdAt, order: .forward)
    ])
    private var babies: [Baby]

    @Query(sort: \TrackingEvent.startTime, order: .reverse)
    private var allEvents: [TrackingEvent]

    @State private var selectedBabyID: UUID?
    @State private var selectedRange: SleepPeriodRange = .sevenDays
    @State private var selectedDay: Date?

    private var selectedBaby: Baby? {
        if let selectedBabyID, let match = babies.first(where: { $0.id == selectedBabyID }) {
            return match
        }
        return babies.first
    }

    private var filteredEvents: [TrackingEvent] {
        guard babies.count > 1, let selectedBaby else {
            return allEvents
        }
        return allEvents.filter { $0.baby?.id == selectedBaby.id }
    }

    private var babyBirthDate: Date? {
        selectedBaby?.birthDate
    }

    private var summary: SleepTrendsSummary {
        SleepChartDataBuilder.build(from: filteredEvents, range: selectedRange)
    }

    private var prediction: SleepPrediction? {
        SleepPredictionEngine.predict(from: filteredEvents, birthDate: babyBirthDate)
    }

    private var selectedDailyTotal: DailySleepTotal? {
        guard let selectedDay else { return nil }
        let targetDay = Calendar.current.startOfDay(for: selectedDay)
        return summary.dailyTotals.first { Calendar.current.isDate($0.day, inSameDayAs: targetDay) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if babies.count > 1 {
                    babyPickerStrip
                }

                periodPicker

                if summary.hasAnyData {
                    averagesCard
                    dailyTotalsChartCard
                    rhythmChartCard
                } else {
                    emptyStateCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(SlumberTheme.background.ignoresSafeArea())
        .navigationTitle("Trends")
        .navigationBarTitleDisplayMode(.large)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onChange(of: selectedRange) { _, _ in
            selectedDay = nil
        }
        .onChange(of: selectedBabyID) { _, _ in
            selectedDay = nil
        }
    }

    // MARK: - Baby Picker

    private var babyPickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(babies.enumerated()), id: \.element.id) { index, baby in
                    let isSelected = selectedBaby?.id == baby.id
                    Button {
                        selectedBabyID = baby.id
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(baby.accentColor.color)
                                .frame(width: 8, height: 8)
                            Text(baby.displayName(fallbackIndex: index))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isSelected ? SlumberTheme.background : SlumberTheme.textPrimary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? baby.accentColor.color : SlumberTheme.cardBackground)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(isSelected ? Color.clear : SlumberTheme.cardBorder, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Period Picker

    private var periodPicker: some View {
        Picker("Time Range", selection: $selectedRange) {
            ForEach(SleepPeriodRange.allCases) { range in
                Text(range.label).tag(range)
            }
        }
        .pickerStyle(.segmented)
        .tint(SlumberTheme.amber)
    }

    // MARK: - Averages Summary

    private var averagesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(selectedRange.label) Overview")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SlumberTheme.textSecondary)

            HStack(spacing: 10) {
                statTile(
                    title: "Daily Avg",
                    value: formatHours(summary.averageDailyHours),
                    subtitle: "\(formatHours(summary.averageNightHours)) night · \(formatHours(summary.averageDayHours)) day"
                )

                statTile(
                    title: "Longest",
                    value: formatHours(summary.longestStretchHours),
                    subtitle: "\(summary.daysWithData) active \(summary.daysWithData == 1 ? "day" : "days")"
                )
            }
        }
        .padding(18)
        .slumberCard()
    }

    private func statTile(title: String, value: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(SlumberTheme.textSecondary)

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(SlumberTheme.textPrimary)

            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(SlumberTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(SlumberTheme.elevatedControl)
        )
    }

    // MARK: - Chart A: Daily Sleep Totals

    private var dailyTotalsChartCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Daily Sleep")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)

                    if let selected = selectedDailyTotal {
                        Text("\(dayCalloutLabel(for: selected.day)) · \(formatHours(selected.totalHours)) (\(selected.sessionCount) \(selected.sessionCount == 1 ? "session" : "sessions"))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(SlumberTheme.amber)
                    } else {
                        Text("Avg \(formatHours(summary.averageDailyHours)) / day · Tap a bar to inspect")
                            .font(.caption)
                            .foregroundStyle(SlumberTheme.textSecondary)
                    }
                }

                Spacer()

                legendView
            }

            Chart {
                ForEach(summary.dailySegments) { segment in
                    BarMark(
                        x: .value("Day", segment.day, unit: .day),
                        y: .value("Hours", segment.hours)
                    )
                    .foregroundStyle(by: .value("Time of Day", segment.category))
                    .opacity(barOpacity(for: segment.day))
                    .cornerRadius(4)
                }

                if summary.averageDailyHours > 0 {
                    RuleMark(y: .value("Average", summary.averageDailyHours))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(SlumberTheme.textSecondary.opacity(0.75))
                }
            }
            .chartForegroundStyleScale([
                SleepTimeOfDay.night: SlumberTheme.amber,
                SleepTimeOfDay.day: SlumberTheme.amber.opacity(0.42),
            ])
            .chartLegend(.hidden)
            .chartXSelection(value: $selectedDay)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: xAxisStride)) { value in
                    if let date = value.as(Date.self) {
                        AxisValueLabel {
                            Text(xAxisLabel(for: date))
                                .font(.caption2)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(SlumberTheme.cardBorder)
                    if let hours = value.as(Double.self) {
                        AxisValueLabel {
                            Text("\(Int(hours))h")
                                .font(.caption2)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        }
                    }
                }
            }
            .frame(height: 200)
        }
        .padding(18)
        .slumberCard()
    }

    private var legendView: some View {
        HStack(spacing: 10) {
            legendDot(color: SlumberTheme.amber, label: "Night")
            legendDot(color: SlumberTheme.amber.opacity(0.42), label: "Day")
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(SlumberTheme.textSecondary)
        }
    }

    // MARK: - Chart B: 24-Hour Sleep Rhythm

    private var rhythmChartCard: some View {
        let projectedBlocks = prediction?.projectedTodayBlocks ?? []

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("24-Hour Sleep Rhythm")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)

                    Text("Shows bedtimes, wake-ups, and wake windows across days")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }

                Spacer()

                if !projectedBlocks.isEmpty {
                    legendDot(color: SlumberTheme.amber.opacity(0.28), label: "Projected")
                }
            }

            Chart {
                ForEach(summary.rhythmBlocks) { block in
                    let clampedEnd = min(24, max(block.endHour, block.startHour + 0.15))
                    let clampedStart = max(0, min(block.startHour, clampedEnd - 0.15))
                    BarMark(
                        x: .value("Day", block.day, unit: .day),
                        yStart: .value("Start", 24 - clampedEnd),
                        yEnd: .value("End", 24 - clampedStart),
                        width: .ratio(0.65)
                    )
                    .foregroundStyle(
                        block.isActive
                            ? SlumberTheme.amber
                            : SlumberTheme.amber.opacity(0.82)
                    )
                    .opacity(barOpacity(for: block.day))
                    .cornerRadius(3)
                }

                ForEach(projectedBlocks) { block in
                    let clampedEnd = min(24, max(block.endHour, block.startHour + 0.15))
                    let clampedStart = max(0, min(block.startHour, clampedEnd - 0.15))
                    BarMark(
                        x: .value("Day", block.day, unit: .day),
                        yStart: .value("Start", 24 - clampedEnd),
                        yEnd: .value("End", 24 - clampedStart),
                        width: .ratio(0.65)
                    )
                    .foregroundStyle(SlumberTheme.amber.opacity(0.24))
                    .opacity(barOpacity(for: block.day))
                    .cornerRadius(3)
                }
            }
            .chartYScale(domain: 0...24)
            .chartXSelection(value: $selectedDay)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: xAxisStride)) { value in
                    if let date = value.as(Date.self) {
                        AxisValueLabel {
                            Text(xAxisLabel(for: date))
                                .font(.caption2)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 6, 12, 18, 24]) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(SlumberTheme.cardBorder)
                    if let hour = value.as(Int.self) {
                        AxisValueLabel {
                            Text(hourAxisLabel(hour))
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(SlumberTheme.textSecondary)
                        }
                    }
                }
            }
            .frame(height: 230)
        }
        .padding(18)
        .slumberCard()
    }

    // MARK: - Empty State

    private var emptyStateCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "chart.bar.xaxis")
                .font(.title)
                .foregroundStyle(SlumberTheme.amber.opacity(0.6))
            Text("No sleep data in this range")
                .font(.headline)
                .foregroundStyle(SlumberTheme.textPrimary)
            Text("Track a few sleep sessions to see daily totals and your 24-hour rhythm.")
                .font(.subheadline)
                .foregroundStyle(SlumberTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 20)
        .slumberCard()
    }

    // MARK: - Formatting Helpers

    private var xAxisStride: Int {
        switch selectedRange {
        case .sevenDays: 1
        case .fourteenDays: 2
        case .thirtyDays: 5
        }
    }

    private func barOpacity(for day: Date) -> Double {
        guard let selected = selectedDailyTotal?.day else { return 1.0 }
        return Calendar.current.isDate(day, inSameDayAs: selected) ? 1.0 : 0.35
    }

    private func xAxisLabel(for date: Date) -> String {
        switch selectedRange {
        case .sevenDays:
            return date.formatted(.dateTime.weekday(.narrow))
        case .fourteenDays, .thirtyDays:
            return date.formatted(.dateTime.day())
        }
    }

    private func dayCalloutLabel(for date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return "Today"
        } else if Calendar.current.isDateInYesterday(date) {
            return "Yesterday"
        }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func hourAxisLabel(_ yValue: Int) -> String {
        switch 24 - yValue {
        case 0, 24: "12a"
        case 6: "6a"
        case 12: "12p"
        case 18: "6p"
        default: "\(24 - yValue)"
        }
    }

    private func formatHours(_ hours: Double) -> String {
        SleepFormatting.formatDuration(hours * 3600)
    }
}

private extension View {
    func slumberCard() -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(SlumberTheme.cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(SlumberTheme.cardBorder, lineWidth: 1)
            )
    }
}

#Preview {
    NavigationStack {
        TrendsView()
    }
    .modelContainer(SharedModelContainer.shared.container)
    .preferredColorScheme(.dark)
}
