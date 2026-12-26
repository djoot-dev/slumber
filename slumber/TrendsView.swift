import Charts
import SwiftData
import SwiftUI

/// Visualizes multi-day sleep, feeding/pumping volume, and diaper patterns with Swift Charts.
struct TrendsView: View {
    private enum TrendsTab: String, Identifiable {
        case sleep
        case volume
        case diapers

        var id: String { rawValue }
    }

    @Query(sort: [
        SortDescriptor(\Baby.sortOrder, order: .forward),
        SortDescriptor(\Baby.createdAt, order: .forward)
    ])
    private var fetchedBabies: [Baby]

    @State private var babyOrder: [UUID] = BabyProfileStore.babyDisplayOrder

    private var babies: [Baby] {
        BabyProfileStore.ordered(fetchedBabies, using: babyOrder)
    }

    @Query(sort: \TrackingEvent.startTime, order: .reverse)
    private var allEvents: [TrackingEvent]

    @State private var selectedBabyID: UUID?
    @State private var selectedTab: TrendsTab = .sleep
    @State private var selectedRange: SleepPeriodRange = .sevenDays
    @State private var selectedDay: Date?
    @State private var showFeedOverlay = true
    @State private var volumeUnit: VolumeUnit = BabyProfileStore.volumeUnit

    private var selectedBaby: Baby? {
        if let selectedBabyID, let match = babies.first(where: { $0.id == selectedBabyID }) {
            return match
        }
        return babies.first
    }

    private var isBottleEnabled: Bool {
        selectedBaby?.trackBottle ?? false
    }

    private var isPumpEnabled: Bool {
        selectedBaby?.trackPumping ?? false
    }

    private var isNursingEnabled: Bool {
        selectedBaby?.trackNursing ?? false
    }

    private var isDiaperEnabled: Bool {
        selectedBaby?.trackDiapers ?? false
    }

    private var canShowFeedOverlay: Bool {
        isBottleEnabled || isNursingEnabled
    }

    private var availableTabs: [TrendsTab] {
        var tabs: [TrendsTab] = [.sleep]
        if isBottleEnabled || isPumpEnabled {
            tabs.append(.volume)
        }
        if isDiaperEnabled {
            tabs.append(.diapers)
        }
        return tabs
    }

    private var activeTab: TrendsTab {
        availableTabs.contains(selectedTab) ? selectedTab : .sleep
    }

    private var filteredEvents: [TrackingEvent] {
        let validEvents = allEvents.filter { !$0.isDetachedOrDeleted }
        guard babies.count > 1, let selectedBaby else {
            return validEvents
        }
        return validEvents.filter { $0.baby?.id == selectedBaby.id }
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

    private var bottleSummary: VolumeTrendsSummary {
        TrendsChartDataBuilder.buildBottle(from: filteredEvents, range: selectedRange)
    }

    private var pumpSummary: VolumeTrendsSummary {
        TrendsChartDataBuilder.buildPump(from: filteredEvents, range: selectedRange)
    }

    private var diaperSummary: DiaperTrendsSummary {
        TrendsChartDataBuilder.buildDiapers(from: filteredEvents, range: selectedRange)
    }

    private var feedRhythmMarkers: [FeedRhythmMarker] {
        guard canShowFeedOverlay else { return [] }
        return TrendsChartDataBuilder.buildFeedRhythmMarkers(
            from: filteredEvents,
            range: selectedRange,
            includeBottle: isBottleEnabled,
            includeNursing: isNursingEnabled
        )
    }

    private var selectedDailyTotal: DailySleepTotal? {
        guard let selectedDay else { return nil }
        let targetDay = Calendar.current.startOfDay(for: selectedDay)
        return summary.dailyTotals.first { Calendar.current.isDate($0.day, inSameDayAs: targetDay) }
    }

    private var selectedBottleTotal: DailyVolumeTotal? {
        guard let selectedDay else { return nil }
        let targetDay = Calendar.current.startOfDay(for: selectedDay)
        return bottleSummary.dailyTotals.first { Calendar.current.isDate($0.day, inSameDayAs: targetDay) }
    }

    private var selectedPumpTotal: DailyVolumeTotal? {
        guard let selectedDay else { return nil }
        let targetDay = Calendar.current.startOfDay(for: selectedDay)
        return pumpSummary.dailyTotals.first { Calendar.current.isDate($0.day, inSameDayAs: targetDay) }
    }

    private var selectedDiaperTotal: DailyDiaperTotal? {
        guard let selectedDay else { return nil }
        let targetDay = Calendar.current.startOfDay(for: selectedDay)
        return diaperSummary.dailyTotals.first { Calendar.current.isDate($0.day, inSameDayAs: targetDay) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if babies.count > 1 {
                    babyPickerStrip
                }

                if availableTabs.count > 1 {
                    categoryTabStrip
                }

                periodPicker

                switch activeTab {
                case .sleep:
                    if summary.hasAnyData {
                        averagesCard
                        dailyTotalsChartCard
                        rhythmChartCard
                    } else {
                        emptyStateCard
                    }

                case .volume:
                    volumeTabContent

                case .diapers:
                    diapersTabContent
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
        .onAppear {
            volumeUnit = BabyProfileStore.volumeUnit
            if !availableTabs.contains(selectedTab) {
                selectedTab = .sleep
            }
        }
        .onChange(of: selectedRange) { _, _ in
            selectedDay = nil
        }
        .onChange(of: selectedTab) { _, _ in
            selectedDay = nil
        }
        .onChange(of: selectedBabyID) { _, _ in
            selectedDay = nil
            if !availableTabs.contains(selectedTab) {
                selectedTab = .sleep
            }
        }
    }

    // MARK: - Category Tabs

    private var categoryTabStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(availableTabs) { tab in
                    let isSelected = activeTab == tab
                    let accent = tabAccentColor(for: tab)
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 6) {
                            tabIcon(for: tab, isSelected: isSelected, accent: accent)
                            Text(tabLabel(for: tab))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(isSelected ? SlumberTheme.background : SlumberTheme.textPrimary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? accent : SlumberTheme.cardBackground)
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

    private func tabLabel(for tab: TrendsTab) -> String {
        switch tab {
        case .sleep:
            return String(localized: "Sleep")
        case .volume:
            if isBottleEnabled && isPumpEnabled {
                return String(localized: "Feeding")
            } else if isBottleEnabled {
                return String(localized: "Bottle")
            } else {
                return String(localized: "Pumping")
            }
        case .diapers:
            return String(localized: "Diapers")
        }
    }

    private func tabAccentColor(for tab: TrendsTab) -> Color {
        switch tab {
        case .sleep:
            return SlumberTheme.amber
        case .volume:
            return isBottleEnabled ? QuickTrackerPalette.bottle : QuickTrackerPalette.pump
        case .diapers:
            return QuickTrackerPalette.wet
        }
    }

    @ViewBuilder
    private func tabIcon(for tab: TrendsTab, isSelected: Bool, accent: Color) -> some View {
        let tint = isSelected ? SlumberTheme.background : accent
        switch tab {
        case .sleep:
            Image(systemName: "moon.zzz.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
        case .volume:
            if isBottleEnabled {
                BabyBottleIconView(size: 13, color: tint)
            } else {
                Image(systemName: "waterbottle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
            }
        case .diapers:
            Image(systemName: "drop.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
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
        .tint(tabAccentColor(for: activeTab))
    }

    // MARK: - Sleep Averages Summary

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
                    subtitle: "\(summary.daysWithData) active days"
                )
            }
        }
        .padding(18)
        .slumberCard()
    }

    private func statTile(title: LocalizedStringKey, value: String, subtitle: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(SlumberTheme.textSecondary)

            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(SlumberTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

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
                        Text("\(dayCalloutLabel(for: selected.day)) · \(formatHours(selected.totalHours)) (\(selected.sessionCount) sessions)")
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

            let maxDailyHours = summary.dailyTotals.map(\.totalHours).max() ?? 0
            let yAxisStride: Double = maxDailyHours <= 4 ? 1 : (maxDailyHours <= 8 ? 2 : (maxDailyHours <= 16 ? 4 : 6))
            let yAxisMax: Double = max(4, ceil(maxDailyHours / yAxisStride) * yAxisStride)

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
            .chartYScale(domain: 0...yAxisMax)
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
                AxisMarks(position: .leading, values: .stride(by: yAxisStride)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                        .foregroundStyle(SlumberTheme.cardBorder)
                    if let hours = value.as(Double.self) {
                        AxisValueLabel {
                            Text("\(Int(hours.rounded()))h")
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

    private func legendDot(color: Color, label: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(SlumberTheme.textSecondary)
        }
    }

    // MARK: - Chart B: 24-Hour Sleep + Feed Rhythm

    private var rhythmChartCard: some View {
        let projectedBlocks = prediction?.projectedTodayBlocks ?? []
        let activeFeedMarkers = (canShowFeedOverlay && showFeedOverlay) ? feedRhythmMarkers : []
        let selectedDayFeedCount: Int? = selectedDay.map { day in
            activeFeedMarkers.filter { Calendar.current.isDate($0.day, inSameDayAs: day) }.count
        }
        let showLegendRow = !projectedBlocks.isEmpty || !summary.rhythmGaps.isEmpty || (canShowFeedOverlay && showFeedOverlay)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(canShowFeedOverlay ? "24-Hour Rhythm" : "24-Hour Sleep Rhythm")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)

                    if let selectedDay, let feedCount = selectedDayFeedCount, canShowFeedOverlay && showFeedOverlay {
                        Text("\(dayCalloutLabel(for: selectedDay)) · \(feedCount) feeds logged")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(QuickTrackerPalette.bottle)
                    } else if canShowFeedOverlay && showFeedOverlay {
                        Text("Sleep blocks with feed dots to spot longer stretches")
                            .font(.caption)
                            .foregroundStyle(SlumberTheme.textSecondary)
                    } else {
                        Text("Shows bedtimes, wake-ups, and wake windows across days")
                            .font(.caption)
                            .foregroundStyle(SlumberTheme.textSecondary)
                    }
                }

                Spacer()

                if canShowFeedOverlay {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            showFeedOverlay.toggle()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(isBottleEnabled ? QuickTrackerPalette.bottle : QuickTrackerPalette.nursing)
                                .frame(width: 7, height: 7)
                            Text("Feeds")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(showFeedOverlay ? SlumberTheme.textPrimary : SlumberTheme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(showFeedOverlay ? SlumberTheme.elevatedControl : Color.clear)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(showFeedOverlay ? SlumberTheme.cardBorder : SlumberTheme.cardBorder.opacity(0.6), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(showFeedOverlay ? "Hide feed dots" : "Show feed dots")
                }
            }

            if showLegendRow {
                HStack(spacing: 12) {
                    if canShowFeedOverlay && showFeedOverlay {
                        if isBottleEnabled {
                            legendDot(color: QuickTrackerPalette.bottle, label: "Bottle")
                        }
                        if isNursingEnabled {
                            legendDot(color: QuickTrackerPalette.nursing, label: "Nursing")
                        }
                    }
                    if !summary.rhythmGaps.isEmpty {
                        legendDot(color: SlumberTheme.amber.opacity(0.22), label: "Awake gap")
                    }
                    if !projectedBlocks.isEmpty {
                        legendDot(color: SlumberTheme.amber.opacity(0.28), label: "Projected")
                    }
                }
            }

            Chart {
                ForEach(summary.rhythmGaps) { gap in
                    let clampedEnd = min(24, max(gap.endHour, gap.startHour + 0.08))
                    let clampedStart = max(0, min(gap.startHour, clampedEnd - 0.08))
                    BarMark(
                        x: .value("Day", gap.day, unit: .day),
                        yStart: .value("Start", 24 - clampedEnd),
                        yEnd: .value("End", 24 - clampedStart),
                        width: .ratio(0.28)
                    )
                    .foregroundStyle(SlumberTheme.amber.opacity(0.2))
                    .opacity(barOpacity(for: gap.day))
                    .cornerRadius(2)
                }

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

                ForEach(activeFeedMarkers) { marker in
                    PointMark(
                        x: .value("Day", marker.day, unit: .day),
                        y: .value("Feed Time", 24 - marker.hour)
                    )
                    .symbol {
                        Circle()
                            .fill(marker.kind == .bottle ? QuickTrackerPalette.bottle : QuickTrackerPalette.nursing)
                            .frame(width: feedDotSize, height: feedDotSize)
                            .overlay(
                                Circle()
                                    .strokeBorder(SlumberTheme.cardBackground, lineWidth: 1.2)
                            )
                    }
                    .opacity(barOpacity(for: marker.day))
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

    // MARK: - Bottle & Pumping Volume Tab

    @ViewBuilder
    private var volumeTabContent: some View {
        if isBottleEnabled {
            if bottleSummary.hasAnyData {
                volumeCard(
                    title: "Daily Bottle",
                    perUnitTitle: "Per Bottle",
                    summary: bottleSummary,
                    selectedTotal: selectedBottleTotal,
                    accent: QuickTrackerPalette.bottle,
                    isBottle: true,
                    showSideSplit: false
                )
            } else {
                trackerEmptyStateCard(
                    icon: "drop.circle",
                    accent: QuickTrackerPalette.bottle,
                    title: "No bottle data in this range",
                    message: "Log a few bottle feeds to see daily volume averages and trends."
                )
            }
        }

        if isPumpEnabled {
            if pumpSummary.hasAnyData {
                volumeCard(
                    title: "Daily Pumping",
                    perUnitTitle: "Per Session",
                    summary: pumpSummary,
                    selectedTotal: selectedPumpTotal,
                    accent: QuickTrackerPalette.pump,
                    isBottle: false,
                    showSideSplit: true
                )
            } else {
                trackerEmptyStateCard(
                    icon: "waterbottle",
                    accent: QuickTrackerPalette.pump,
                    title: "No pumping data in this range",
                    message: "Record pump volumes to see daily output totals and averages."
                )
            }
        }
    }

    private func volumeCard(
        title: LocalizedStringKey,
        perUnitTitle: LocalizedStringKey,
        summary: VolumeTrendsSummary,
        selectedTotal: DailyVolumeTotal?,
        accent: Color,
        isBottle: Bool,
        showSideSplit: Bool
    ) -> some View {
        let avgDailyDisplay = formatVolume(summary.averageDailyMl)
        let avgPerSessionDisplay = formatVolume(summary.averagePerSessionMl)
        let sessionsPerDay = formatDecimal(summary.averageSessionsPerDay)
        let secondarySubtitle: LocalizedStringKey = {
            if showSideSplit && (summary.averageLeftMl > 0 || summary.averageRightMl > 0) {
                return "L \(formatVolumeValue(summary.averageLeftMl)) · R \(formatVolumeValue(summary.averageRightMl)) \(volumeUnit.label)"
            }
            return "\(summary.daysWithData) active days"
        }()

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textPrimary)

                if let selected = selectedTotal {
                    if isBottle {
                        Text("\(dayCalloutLabel(for: selected.day)) · \(volumeUnit.format(ml: selected.totalMl)) (\(selected.sessionCount) bottles)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(accent)
                    } else {
                        Text("\(dayCalloutLabel(for: selected.day)) · \(volumeUnit.format(ml: selected.totalMl)) (\(selected.sessionCount) sessions)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(accent)
                    }
                } else {
                    Text("Avg \(avgDailyDisplay) / day · Tap a bar to inspect")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }
            }

            HStack(spacing: 10) {
                statTile(
                    title: "Daily Avg",
                    value: avgDailyDisplay,
                    subtitle: isBottle ? "\(sessionsPerDay) bottles / day" : "\(sessionsPerDay) sessions / day"
                )

                statTile(
                    title: perUnitTitle,
                    value: avgPerSessionDisplay,
                    subtitle: secondarySubtitle
                )
            }

            Chart {
                ForEach(summary.dailyTotals) { total in
                    BarMark(
                        x: .value("Day", total.day, unit: .day),
                        y: .value("Volume", volumeUnit.chartValue(fromMl: Double(total.totalMl)))
                    )
                    .foregroundStyle(accent)
                    .opacity(barOpacity(for: total.day))
                    .cornerRadius(4)
                }

                if summary.averageDailyMl > 0 {
                    RuleMark(y: .value("Average", volumeUnit.chartValue(fromMl: summary.averageDailyMl)))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(SlumberTheme.textSecondary.opacity(0.75))
                }
            }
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
                    if let rawValue = value.as(Double.self) {
                        AxisValueLabel {
                            Text(volumeAxisLabel(rawValue))
                                .font(.caption2)
                                .monospacedDigit()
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

    // MARK: - Diapers Tab

    @ViewBuilder
    private var diapersTabContent: some View {
        if diaperSummary.hasAnyData {
            diaperAveragesCard
            dailyDiapersChartCard
        } else {
            trackerEmptyStateCard(
                icon: "drop.fill",
                accent: QuickTrackerPalette.wet,
                title: "No diaper data in this range",
                message: "Log diaper changes to track daily totals and wet-diaper averages."
            )
        }
    }

    private var diaperAveragesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(selectedRange.label) Overview")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SlumberTheme.textSecondary)

            HStack(spacing: 10) {
                statTile(
                    title: "Daily Avg",
                    value: formatDecimal(diaperSummary.averageDailyTotal),
                    subtitle: "\(formatDecimal(diaperSummary.averageDailyWet)) wet · \(formatDecimal(diaperSummary.averageDailyDirty)) dirty"
                )

                statTile(
                    title: "Wet / Day",
                    value: formatDecimal(diaperSummary.averageDailyWet),
                    subtitle: "\(diaperSummary.todayWetCount) wet today · \(diaperSummary.daysWithData) active days"
                )
            }
        }
        .padding(18)
        .slumberCard()
    }

    private var dailyDiapersChartCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Daily Diapers")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)

                    if let selected = selectedDiaperTotal {
                        Text("\(dayCalloutLabel(for: selected.day)) · \(selected.totalCount) diapers (\(selected.totalWetCount) wet · \(selected.totalDirtyCount) dirty)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(QuickTrackerPalette.wet)
                    } else {
                        Text("Avg \(formatDecimal(diaperSummary.averageDailyTotal)) / day · Tap a bar to inspect")
                            .font(.caption)
                            .foregroundStyle(SlumberTheme.textSecondary)
                    }
                }

                Spacer()

                HStack(spacing: 8) {
                    legendDot(color: QuickTrackerPalette.wet, label: "Wet")
                    legendDot(color: QuickTrackerPalette.success, label: "Both")
                    legendDot(color: QuickTrackerPalette.dirty, label: "Dirty")
                }
            }

            Chart {
                ForEach(diaperSummary.dailySegments) { segment in
                    BarMark(
                        x: .value("Day", segment.day, unit: .day),
                        y: .value("Count", segment.count)
                    )
                    .foregroundStyle(by: .value("Kind", segment.category))
                    .opacity(barOpacity(for: segment.day))
                    .cornerRadius(4)
                }

                if diaperSummary.averageDailyTotal > 0 {
                    RuleMark(y: .value("Average", diaperSummary.averageDailyTotal))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .foregroundStyle(SlumberTheme.textSecondary.opacity(0.75))
                }
            }
            .chartForegroundStyleScale([
                DiaperChartCategory.wet: QuickTrackerPalette.wet,
                DiaperChartCategory.both: QuickTrackerPalette.success,
                DiaperChartCategory.dirty: QuickTrackerPalette.dirty,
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
                    if let count = value.as(Int.self) {
                        AxisValueLabel {
                            Text("\(count)")
                                .font(.caption2)
                                .monospacedDigit()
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

    // MARK: - Empty States

    private var emptyStateCard: some View {
        trackerEmptyStateCard(
            icon: "chart.bar.xaxis",
            accent: SlumberTheme.amber,
            title: "No sleep data in this range",
            message: "Track a few sleep sessions to see daily totals and your 24-hour rhythm."
        )
    }

    private func trackerEmptyStateCard(icon: String, accent: Color, title: LocalizedStringKey, message: LocalizedStringKey) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title)
                .foregroundStyle(accent.opacity(0.6))
            Text(title)
                .font(.headline)
                .foregroundStyle(SlumberTheme.textPrimary)
            Text(message)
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

    private var feedDotSize: CGFloat {
        switch selectedRange {
        case .sevenDays: 7
        case .fourteenDays: 6
        case .thirtyDays: 5
        }
    }

    private func barOpacity(for day: Date) -> Double {
        guard let selectedDay else { return 1.0 }
        return Calendar.current.isDate(day, inSameDayAs: selectedDay) ? 1.0 : 0.35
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
            return String(localized: "Today")
        } else if Calendar.current.isDateInYesterday(date) {
            return String(localized: "Yesterday")
        }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    private func hourAxisLabel(_ yValue: Int) -> String {
        switch 24 - yValue {
        case 0, 24: String(localized: "12a")
        case 6: String(localized: "6a")
        case 12: String(localized: "12p")
        case 18: String(localized: "6p")
        default: "\(24 - yValue)"
        }
    }

    private func formatHours(_ hours: Double) -> String {
        SleepFormatting.formatDuration(hours * 3600)
    }

    private func formatVolume(_ ml: Double) -> String {
        volumeUnit.format(ml: Int(ml.rounded()))
    }

    private func formatVolumeValue(_ ml: Double) -> String {
        volumeUnit.formatValue(ml: Int(ml.rounded()))
    }

    private func volumeAxisLabel(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        return "\(rounded) \(volumeUnit.label)"
    }

    private func formatDecimal(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded.formatted(.number.precision(.fractionLength(0...1)))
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
