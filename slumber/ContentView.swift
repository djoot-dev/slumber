import SwiftData
import SwiftUI
import WidgetKit

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: \TrackingEvent.startTime, order: .reverse)
    private var allEvents: [TrackingEvent]

    @AppStorage(BabyProfileStore.birthDateKey, store: BabyProfileStore.userDefaults)
    private var birthDateTimestamp: Double = 0

    @State private var selectedEvent: TrackingEvent?
    @State private var showBabyProfile = false
    @State private var isToggling = false
    @State private var errorMessage: String?
    @State private var lastRefreshDate = Date()

    private var babyBirthDate: Date? {
        birthDateTimestamp > 0 ? Date(timeIntervalSince1970: birthDateTimestamp) : nil
    }

    private var sleepEvents: [TrackingEvent] {
        // Reading lastRefreshDate ensures scenePhase foregrounding re-evaluates derived state.
        _ = lastRefreshDate
        return allEvents.filter { $0.type == .sleep }
    }

    private var activeSleep: TrackingEvent? {
        sleepEvents.first { $0.isActive }
    }

    private var lastCompletedSleep: TrackingEvent? {
        sleepEvents.first { !$0.isActive }
    }

    var body: some View {
        NavigationStack {
            List {
                heroStatusCard
                    .slumberListRow(insets: EdgeInsets(top: 12, leading: 16, bottom: 10, trailing: 16))

                predictionCard
                    .slumberListRow(insets: EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))

                todaySummaryCard
                    .slumberListRow(insets: EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))

                recentHistoryHeader
                    .slumberListRow(insets: EdgeInsets(top: 10, leading: 20, bottom: 7, trailing: 16))

                recentHistoryRows
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .background(SlumberTheme.background.ignoresSafeArea())
            .navigationTitle("Slumber")
            .navigationBarTitleDisplayMode(.large)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showBabyProfile = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "figure.child")
                                .font(.body.weight(.semibold))
                            if let babyBirthDate {
                                Text(BabyProfileStore.ageDisplayString(from: babyBirthDate))
                                    .font(.caption.weight(.semibold))
                            }
                        }
                        .foregroundStyle(SlumberTheme.amber)
                    }
                    .accessibilityLabel("Baby Profile")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        TrendsView()
                    } label: {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(SlumberTheme.amber)
                    }
                    .accessibilityLabel("Sleep Trends")
                }
            }
            .sheet(item: $selectedEvent) { event in
                EditEventSheet(event: event)
                    .preferredColorScheme(.dark)
            }
            .sheet(isPresented: $showBabyProfile) {
                BabyProfileSheet()
                    .preferredColorScheme(.dark)
            }
            .alert("Unable to Update Sleep", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    Task {
                        await refreshExternalChanges()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Hero Status Card

    private var heroStatusCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                Image(systemName: heroStatusIcon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(SlumberTheme.amber)

                Text(heroStatusTitle)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.amber)

                Spacer()

                if let activeSleep {
                    Text("Started \(activeSleep.startTime.formatted(date: .omitted, time: .shortened))")
                        .font(.subheadline)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }
            }

            if let activeSleep {
                if activeSleep.isPaused {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(SleepFormatting.formatLiveTimer(duration: activeSleep.duration()))
                            .font(.system(size: 54, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(SlumberTheme.amber.opacity(0.65))
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if let pausedAt = activeSleep.pausedAt {
                            Text("Paused at \(pausedAt.formatted(date: .omitted, time: .shortened))")
                                .font(.subheadline)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        }
                    }
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(SleepFormatting.formatLiveTimer(duration: activeSleep.duration(at: context.date)))
                            .font(.system(size: 54, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(SlumberTheme.amber)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    VStack(alignment: .leading, spacing: 6) {
                        if let lastEnd = lastCompletedSleep?.endTime {
                            Text("Awake for \(SleepFormatting.formatDuration(context.date.timeIntervalSince(lastEnd)))")
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(SlumberTheme.textPrimary)

                            Text("Last woke at \(lastEnd.formatted(date: .omitted, time: .shortened))")
                                .font(.subheadline)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        } else {
                            Text("Ready to track")
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(SlumberTheme.textPrimary)

                            Text("Tap below when baby falls asleep")
                                .font(.subheadline)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            if let activeSleep {
                HStack(spacing: 12) {
                    Button {
                        Task {
                            await togglePause()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: activeSleep.isPaused ? "play.fill" : "pause.fill")
                                .font(.title3.weight(.semibold))
                            Text(activeSleep.isPaused ? "Resume" : "Pause")
                                .font(.title3.weight(.bold))
                        }
                        .foregroundStyle(activeSleep.isPaused ? SlumberTheme.background : SlumberTheme.amber)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 64)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(activeSleep.isPaused ? SlumberTheme.amber : SlumberTheme.elevatedControl)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(
                                    activeSleep.isPaused ? Color.clear : SlumberTheme.amberBorder,
                                    lineWidth: 1.5
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isToggling)
                    .opacity(isToggling ? 0.65 : 1)
                    .sensoryFeedback(.impact(weight: .light), trigger: activeSleep.isPaused)

                    Button {
                        Task {
                            await toggleSleep()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sunrise.fill")
                                .font(.title3.weight(.semibold))
                            Text("Wake Up")
                                .font(.title3.weight(.bold))
                        }
                        .foregroundStyle(SlumberTheme.amber)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 64)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(SlumberTheme.amberTint)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(SlumberTheme.amberBorder, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isToggling)
                    .opacity(isToggling ? 0.65 : 1)
                    .sensoryFeedback(.impact(weight: .medium), trigger: activeSleep.id)
                }
            } else {
                Button {
                    Task {
                        await toggleSleep()
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "moon.fill")
                            .font(.title3.weight(.semibold))
                        Text("Start Sleep")
                            .font(.title3.weight(.bold))
                    }
                    .foregroundStyle(SlumberTheme.background)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 64)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(SlumberTheme.amber)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isToggling)
                .opacity(isToggling ? 0.65 : 1)
                .sensoryFeedback(.impact(weight: .medium), trigger: activeSleep?.id)
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(SlumberTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    activeSleep != nil ? SlumberTheme.amberBorder : SlumberTheme.cardBorder,
                    lineWidth: 1
                )
        )
    }

    private var heroStatusIcon: String {
        guard let activeSleep else { return "sun.horizon.fill" }
        return activeSleep.isPaused ? "pause.circle.fill" : "moon.zzz.fill"
    }

    private var heroStatusTitle: String {
        guard let activeSleep else { return "Awake" }
        return activeSleep.isPaused ? "Paused" : "Sleeping"
    }

    // MARK: - Sleep Prediction Card

    private var predictionCard: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            if let prediction = SleepPredictionEngine.predict(
                from: sleepEvents,
                birthDate: babyBirthDate,
                referenceDate: context.date
            ) {
                populatedPredictionCard(prediction, referenceDate: context.date)
            } else {
                emptyPredictionCard
            }
        }
    }

    private func populatedPredictionCard(_ prediction: SleepPrediction, referenceDate: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.amber)

                Text(predictionTitle(for: prediction))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary)

                Spacer()

                Text(prediction.source.badgeLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(SlumberTheme.amber)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(SlumberTheme.amberTint)
                    )
            }

            switch prediction.state {
            case let .nextSleep(windowStart, windowEnd, targetTime, expectedDuration, isBedtime):
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(targetTime.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SlumberTheme.textPrimary)

                    Text(relativeCountdownLabel(to: targetTime, windowStart: windowStart, windowEnd: windowEnd, at: referenceDate))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.amber)

                    Spacer()
                }

                Text("\(windowRangeLabel(start: windowStart, end: windowEnd)) · \(isBedtime ? "Night" : "Est. \(SleepFormatting.formatDuration(expectedDuration))") · Wake window ~\(SleepFormatting.formatDuration(prediction.typicalWakeWindow))")
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary)

            case let .expectedWake(windowStart, windowEnd, targetTime, isNightSleep):
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(targetTime.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SlumberTheme.textPrimary)

                    Text(relativeCountdownLabel(to: targetTime, windowStart: windowStart, windowEnd: windowEnd, at: referenceDate))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.amber)

                    Spacer()
                }

                Text("\(windowRangeLabel(start: windowStart, end: windowEnd)) · Typical \(isNightSleep ? "night" : "nap ~\(SleepFormatting.formatDuration(prediction.typicalNapDuration))")")
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(SlumberTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(SlumberTheme.cardBorder, lineWidth: 1)
        )
    }

    private var emptyPredictionCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.title3.weight(.semibold))
                .foregroundStyle(SlumberTheme.amber)

            VStack(alignment: .leading, spacing: 3) {
                Text("Predict Next Sleep")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textPrimary)

                Text("Add baby's birth date or log 3 sleeps to unlock predictions.")
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary)
            }

            Spacer(minLength: 8)

            Button("Set Age") {
                showBabyProfile = true
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(SlumberTheme.background)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule(style: .continuous)
                    .fill(SlumberTheme.amber)
            )
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(SlumberTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(SlumberTheme.cardBorder, lineWidth: 1)
        )
    }

    private func predictionTitle(for prediction: SleepPrediction) -> String {
        switch prediction.state {
        case let .nextSleep(_, _, _, _, isBedtime):
            return isBedtime ? "Estimated Bedtime" : "Next Nap"
        case .expectedWake:
            return "Expected Wake"
        }
    }

    private func windowRangeLabel(start: Date, end: Date) -> String {
        "\(start.formatted(date: .omitted, time: .shortened))–\(end.formatted(date: .omitted, time: .shortened))"
    }

    private func relativeCountdownLabel(to target: Date, windowStart: Date, windowEnd: Date, at now: Date) -> String {
        if now >= windowStart && now <= windowEnd {
            return "Sweet spot"
        }
        let delta = target.timeIntervalSince(now)
        if delta > 0 {
            return "in \(SleepFormatting.formatDuration(delta))"
        } else {
            return "\(SleepFormatting.formatDuration(-delta)) past"
        }
    }

    // MARK: - Today's Summary

    private var todaySummaryCard: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let summary = todaySummary(at: context.date)

            VStack(alignment: .leading, spacing: 14) {
                Text("Today's Summary")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary)

                HStack(spacing: 12) {
                    summaryStatTile(
                        title: "Total Sleep",
                        value: SleepFormatting.formatDuration(summary.totalDuration),
                        icon: "bed.double.fill"
                    )

                    summaryStatTile(
                        title: "Sessions",
                        value: "\(summary.sessionCount)",
                        icon: "moon.stars.fill"
                    )
                }
            }
            .padding(18)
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

    private func summaryStatTile(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SlumberTheme.amber)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SlumberTheme.textSecondary)
            }

            Text(value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(SlumberTheme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(SlumberTheme.elevatedControl)
        )
    }

    // MARK: - Recent History

    private var recentHistoryHeader: some View {
        Text("Recent History")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(SlumberTheme.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var recentHistoryRows: some View {
        if sleepEvents.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "moon.zzz")
                    .font(.title)
                    .foregroundStyle(SlumberTheme.amber.opacity(0.6))
                Text("No sleep sessions yet")
                    .font(.headline)
                    .foregroundStyle(SlumberTheme.textPrimary)
                Text("Tap Start Sleep above to log your first session.")
                    .font(.subheadline)
                    .foregroundStyle(SlumberTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 32)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(SlumberTheme.cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(SlumberTheme.cardBorder, lineWidth: 1)
            )
            .slumberListRow(insets: EdgeInsets(top: 5, leading: 16, bottom: 32, trailing: 16))
        } else {
            ForEach(sleepEvents) { event in
                let isLast = event.id == sleepEvents.last?.id
                Button {
                    selectedEvent = event
                } label: {
                    SleepHistoryRow(event: event)
                }
                .buttonStyle(.plain)
                .slumberListRow(
                    insets: EdgeInsets(top: 5, leading: 16, bottom: isLast ? 32 : 5, trailing: 16)
                )
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        Task {
                            await deleteSleep(event)
                        }
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .tint(SlumberTheme.destructive)
                }
            }
        }
    }

    // MARK: - Actions & Calculations

    private func toggleSleep() async {
        guard !isToggling else { return }
        isToggling = true
        defer { isToggling = false }

        do {
            try await TrackingManager.shared.toggleEvent(type: .sleep)
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func togglePause() async {
        guard !isToggling else { return }
        isToggling = true
        defer { isToggling = false }

        do {
            try await TrackingManager.shared.togglePause(type: .sleep)
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteSleep(_ event: TrackingEvent) async {
        do {
            try await TrackingManager.shared.deleteEvent(event)
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refreshExternalChanges() async {
        // Trigger a fresh fetch from TrackingManager so widget/Live Activity updates are reflected.
        _ = try? await TrackingManager.shared.fetchActiveEvent(type: .sleep)
        _ = try? await TrackingManager.shared.fetchRecentEvents(limit: 50)
        lastRefreshDate = Date()
    }

    private func todaySummary(at referenceDate: Date) -> (totalDuration: TimeInterval, sessionCount: Int) {
        let startOfToday = Calendar.current.startOfDay(for: referenceDate)
        var totalDuration: TimeInterval = 0
        var sessionCount = 0

        for event in sleepEvents {
            let effectiveEnd = event.endTime ?? event.pausedAt ?? referenceDate
            let clampedStart = max(event.startTime, startOfToday)
            let clampedEnd = min(effectiveEnd, referenceDate)
            let rawOverlap = clampedEnd.timeIntervalSince(clampedStart)
            let overlap = min(rawOverlap, event.duration(at: referenceDate))

            if overlap > 0 {
                totalDuration += overlap
                sessionCount += 1
            } else if Calendar.current.isDate(event.startTime, inSameDayAs: referenceDate) {
                sessionCount += 1
            }
        }

        return (totalDuration, sessionCount)
    }
}

// MARK: - History Row

private struct SleepHistoryRow: View {
    let event: TrackingEvent

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(SlumberTheme.amberTint)
                    .frame(width: 42, height: 42)
                Image(systemName: event.isPaused ? "pause.circle.fill" : (event.isActive ? "moon.zzz.fill" : "moon.fill"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.amber)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(timeRangeText)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)

                    if event.isActive {
                        Text(event.isPaused ? "PAUSED" : "LIVE")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(SlumberTheme.amber)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(SlumberTheme.amberTint)
                            )
                    }
                }

                Text(SleepFormatting.relativeDayLabel(for: event.startTime))
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary)
            }

            Spacer()

            HStack(spacing: 6) {
                Text(durationText)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(event.isActive ? SlumberTheme.amber : SlumberTheme.textPrimary)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary.opacity(0.6))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(SlumberTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    event.isActive ? SlumberTheme.amberBorder : SlumberTheme.cardBorder,
                    lineWidth: 1
                )
        )
    }

    private var timeRangeText: String {
        let start = event.startTime.formatted(date: .omitted, time: .shortened)
        if let endTime = event.endTime {
            let end = endTime.formatted(date: .omitted, time: .shortened)
            return "\(start) – \(end)"
        }
        return event.isPaused ? "\(start) – Paused" : "\(start) – Ongoing"
    }

    private var durationText: String {
        SleepFormatting.formatDuration(event.duration())
    }
}

private extension View {
    func slumberListRow(insets: EdgeInsets) -> some View {
        self
            .listRowInsets(insets)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

#Preview {
    ContentView()
        .modelContainer(SharedModelContainer.shared.container)
        .preferredColorScheme(.dark)
}
