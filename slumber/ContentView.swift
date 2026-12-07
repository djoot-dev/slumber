import SwiftData
import SwiftUI
import WidgetKit

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: [
        SortDescriptor(\Baby.sortOrder, order: .forward),
        SortDescriptor(\Baby.createdAt, order: .forward)
    ])
    private var babies: [Baby]

    @Query(sort: \TrackingEvent.startTime, order: .reverse)
    private var allEvents: [TrackingEvent]

    @State private var selectedEvent: TrackingEvent?
    @State private var profileSheetBabyID: UUID?
    @State private var showBabyProfile = false
    @State private var togglingBabyIDs: Set<UUID> = []
    @State private var errorMessage: String?
    @State private var lastRefreshDate = Date()
    private let cloudSync = CloudKitSyncManager.shared

    private var isMultiBaby: Bool {
        babies.count > 1
    }

    private var primaryBaby: Baby? {
        babies.first
    }

    private var sleepEvents: [TrackingEvent] {
        // Reading lastRefreshDate ensures scenePhase foregrounding re-evaluates derived state.
        _ = lastRefreshDate
        return allEvents.filter { $0.type == .sleep }
    }

    private func sleepEvents(for baby: Baby) -> [TrackingEvent] {
        if babies.count <= 1 {
            return sleepEvents
        }
        return sleepEvents.filter { $0.baby?.id == baby.id }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(babies.enumerated()), id: \.element.id) { index, baby in
                    let babyEvents = sleepEvents(for: baby)
                    BabyHeroCard(
                        baby: baby,
                        fallbackIndex: index,
                        isMultiBaby: isMultiBaby,
                        events: babyEvents,
                        isToggling: togglingBabyIDs.contains(baby.id),
                        onToggleSleep: {
                            Task {
                                await toggleSleep(for: baby)
                            }
                        },
                        onTogglePause: {
                            Task {
                                await togglePause(for: baby)
                            }
                        },
                        onOpenProfile: {
                            profileSheetBabyID = baby.id
                            showBabyProfile = true
                        }
                    )
                    .slumberListRow(
                        insets: EdgeInsets(
                            top: index == 0 ? 12 : 6,
                            leading: 16,
                            bottom: index == babies.count - 1 ? 10 : 6,
                            trailing: 16
                        )
                    )
                }

                if !isMultiBaby, let baby = primaryBaby {
                    singleBabyPredictionCard(for: baby)
                        .slumberListRow(insets: EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
                }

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
                        profileSheetBabyID = primaryBaby?.id
                        showBabyProfile = true
                    } label: {
                        toolbarProfileLabel
                    }
                    .accessibilityLabel(isMultiBaby ? "Manage Babies" : "Baby Profile")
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
                BabyProfileSheet(initialBabyID: profileSheetBabyID)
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
            .alert("iCloud Sharing", isPresented: Binding(
                get: { cloudSync.shareErrorMessage != nil || cloudSync.shareStatusBannerMessage != nil },
                set: {
                    if !$0 {
                        cloudSync.shareErrorMessage = nil
                        cloudSync.shareStatusBannerMessage = nil
                    }
                }
            )) {
                Button("OK", role: .cancel) {
                    cloudSync.shareErrorMessage = nil
                    cloudSync.shareStatusBannerMessage = nil
                }
            } message: {
                Text(cloudSync.shareErrorMessage ?? cloudSync.shareStatusBannerMessage ?? "")
            }
            .task {
                _ = try? TrackingManager.shared.fetchBabies()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    Task {
                        await refreshExternalChanges()
                        cloudSync.handleSceneDidBecomeActive()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Toolbar Profile Pill

    @ViewBuilder
    private var toolbarProfileLabel: some View {
        if isMultiBaby {
            HStack(spacing: 5) {
                Image(systemName: "figure.2")
                    .font(.body.weight(.semibold))
                Text("\(babies.count) Babies")
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(SlumberTheme.amber)
        } else if let baby = primaryBaby {
            HStack(spacing: 5) {
                Image(systemName: "figure.child")
                    .font(.body.weight(.semibold))

                let labelParts = singleBabyToolbarParts(for: baby)
                if !labelParts.isEmpty {
                    Text(labelParts.joined(separator: " · "))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(baby.accentColor.color)
        } else {
            Image(systemName: "figure.child")
                .font(.body.weight(.semibold))
                .foregroundStyle(SlumberTheme.amber)
        }
    }

    private func singleBabyToolbarParts(for baby: Baby) -> [String] {
        var parts: [String] = []
        if baby.hasName {
            parts.append(baby.trimmedName)
        }
        if let birthDate = baby.birthDate {
            parts.append(BabyProfileStore.ageDisplayString(from: birthDate))
        }
        return parts
    }

    // MARK: - Single Baby Prediction Card

    private func singleBabyPredictionCard(for baby: Baby) -> some View {
        let accent = baby.accentColor
        return TimelineView(.periodic(from: .now, by: 60)) { context in
            if let prediction = SleepPredictionEngine.predict(
                from: sleepEvents(for: baby),
                birthDate: baby.birthDate,
                referenceDate: context.date
            ) {
                populatedPredictionCard(prediction, accent: accent, referenceDate: context.date)
            } else {
                emptyPredictionCard(for: baby)
            }
        }
    }

    private func populatedPredictionCard(
        _ prediction: SleepPrediction,
        accent: BabyColor,
        referenceDate: Date
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent.color)

                Text(SleepPredictionCopy.title(for: prediction))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary)

                Spacer()

                Text(prediction.source.badgeLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent.color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(accent.tint)
                    )
            }

            switch prediction.state {
            case let .nextSleep(windowStart, windowEnd, targetTime, expectedDuration, isBedtime):
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(targetTime.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SlumberTheme.textPrimary)

                    Text(SleepPredictionCopy.relativeCountdown(to: targetTime, windowStart: windowStart, windowEnd: windowEnd, at: referenceDate))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent.color)

                    Spacer()
                }

                Text("\(SleepPredictionCopy.windowRange(start: windowStart, end: windowEnd)) · \(isBedtime ? "Night" : "Est. \(SleepFormatting.formatDuration(expectedDuration))") · Wake window ~\(SleepFormatting.formatDuration(prediction.typicalWakeWindow))")
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary)

            case let .expectedWake(windowStart, windowEnd, targetTime, isNightSleep):
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(targetTime.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(SlumberTheme.textPrimary)

                    Text(SleepPredictionCopy.relativeCountdown(to: targetTime, windowStart: windowStart, windowEnd: windowEnd, at: referenceDate))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent.color)

                    Spacer()
                }

                Text("\(SleepPredictionCopy.windowRange(start: windowStart, end: windowEnd)) · Typical \(isNightSleep ? "night" : "nap ~\(SleepFormatting.formatDuration(prediction.typicalNapDuration))")")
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

    private func emptyPredictionCard(for baby: Baby) -> some View {
        let accent = baby.accentColor
        return HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.title3.weight(.semibold))
                .foregroundStyle(accent.color)

            VStack(alignment: .leading, spacing: 3) {
                Text("Predict Next Sleep")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textPrimary)

                Text("Add birth date or log 3 sleeps to unlock predictions.")
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary)
            }

            Spacer(minLength: 8)

            Button("Set Age") {
                profileSheetBabyID = baby.id
                showBabyProfile = true
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(SlumberTheme.background)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule(style: .continuous)
                    .fill(accent.color)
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

    // MARK: - Today's Summary

    private var todaySummaryCard: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 14) {
                Text("Today's Summary")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary)

                if isMultiBaby {
                    VStack(spacing: 10) {
                        ForEach(Array(babies.enumerated()), id: \.element.id) { index, baby in
                            let summary = todaySummary(for: sleepEvents(for: baby), at: context.date)
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(baby.accentColor.color)
                                    .frame(width: 9, height: 9)

                                Text(baby.displayName(fallbackIndex: index))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(SlumberTheme.textPrimary)
                                    .lineLimit(1)

                                Spacer()

                                Text(SleepFormatting.formatDuration(summary.totalDuration))
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(SlumberTheme.textPrimary)

                                Text("· \(summary.sessionCount) \(summary.sessionCount == 1 ? "session" : "sessions")")
                                    .font(.caption)
                                    .foregroundStyle(SlumberTheme.textSecondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(SlumberTheme.elevatedControl)
                            )
                        }
                    }
                } else {
                    let summary = todaySummary(for: sleepEvents, at: context.date)
                    let accent = primaryBaby?.accentColor.color ?? SlumberTheme.amber

                    HStack(spacing: 12) {
                        summaryStatTile(
                            title: "Total Sleep",
                            value: SleepFormatting.formatDuration(summary.totalDuration),
                            icon: "bed.double.fill",
                            accent: accent
                        )

                        summaryStatTile(
                            title: "Sessions",
                            value: "\(summary.sessionCount)",
                            icon: "moon.stars.fill",
                            accent: accent
                        )
                    }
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

    private func summaryStatTile(title: String, value: String, icon: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent)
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
                let babyIndex = babies.firstIndex(where: { $0.id == event.baby?.id })
                Button {
                    selectedEvent = event
                } label: {
                    SleepHistoryRow(
                        event: event,
                        babyIndex: babyIndex,
                        showBabyTag: isMultiBaby
                    )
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

    private func toggleSleep(for baby: Baby) async {
        guard !togglingBabyIDs.contains(baby.id) else { return }
        togglingBabyIDs.insert(baby.id)
        defer { togglingBabyIDs.remove(baby.id) }

        do {
            try await TrackingManager.shared.toggleEvent(type: .sleep, for: baby.id)
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func togglePause(for baby: Baby) async {
        guard !togglingBabyIDs.contains(baby.id) else { return }
        togglingBabyIDs.insert(baby.id)
        defer { togglingBabyIDs.remove(baby.id) }

        do {
            try await TrackingManager.shared.togglePause(type: .sleep, for: baby.id)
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
        _ = try? TrackingManager.shared.fetchBabies()
        _ = try? await TrackingManager.shared.fetchActiveEvent(type: .sleep)
        _ = try? await TrackingManager.shared.fetchRecentEvents(limit: 50)
        lastRefreshDate = Date()
    }

    private func todaySummary(
        for events: [TrackingEvent],
        at referenceDate: Date
    ) -> (totalDuration: TimeInterval, sessionCount: Int) {
        let startOfToday = Calendar.current.startOfDay(for: referenceDate)
        var totalDuration: TimeInterval = 0
        var sessionCount = 0

        for event in events {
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

// MARK: - Baby Hero Card

private struct BabyHeroCard: View {
    let baby: Baby
    let fallbackIndex: Int
    let isMultiBaby: Bool
    let events: [TrackingEvent]
    let isToggling: Bool
    let onToggleSleep: () -> Void
    let onTogglePause: () -> Void
    let onOpenProfile: () -> Void

    private var accent: BabyColor {
        baby.accentColor
    }

    private var activeSleep: TrackingEvent? {
        events.first { $0.isActive }
    }

    private var lastCompletedSleep: TrackingEvent? {
        events.first { !$0.isActive }
    }

    private var statusIcon: String {
        guard let activeSleep else { return "sun.horizon.fill" }
        return activeSleep.isPaused ? "pause.circle.fill" : "moon.zzz.fill"
    }

    private var statusLabel: String {
        guard let activeSleep else { return "Awake" }
        return activeSleep.isPaused ? "Paused" : "Sleeping"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isMultiBaby ? 14 : 20) {
            cardHeader

            statusContent

            if isMultiBaby {
                inlinePredictionStrip
            }

            actionButtons
        }
        .padding(isMultiBaby ? 16 : 20)
        .background(
            RoundedRectangle(cornerRadius: isMultiBaby ? 22 : 24, style: .continuous)
                .fill(SlumberTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: isMultiBaby ? 22 : 24, style: .continuous)
                .strokeBorder(
                    activeSleep != nil ? accent.border : SlumberTheme.cardBorder,
                    lineWidth: 1
                )
        )
    }

    private var cardHeader: some View {
        HStack(spacing: 8) {
            if isMultiBaby {
                Button(action: onOpenProfile) {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(accent.color)
                            .frame(width: 10, height: 10)

                        Text(baby.displayName(fallbackIndex: fallbackIndex))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(SlumberTheme.textPrimary)
                            .lineLimit(1)

                        if let birthDate = baby.birthDate {
                            Text(BabyProfileStore.ageDisplayString(from: birthDate))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(SlumberTheme.textSecondary)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 8)

                HStack(spacing: 5) {
                    Image(systemName: statusIcon)
                        .font(.caption.weight(.semibold))
                    Text(statusLabel)
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(accent.color)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(accent.tint)
                )
            } else {
                Image(systemName: statusIcon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(accent.color)

                Text(baby.hasName ? "\(baby.trimmedName) · \(statusLabel)" : statusLabel)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(accent.color)
                    .lineLimit(1)

                Spacer()

                if let activeSleep {
                    Text("Started \(activeSleep.startTime.formatted(date: .omitted, time: .shortened))")
                        .font(.subheadline)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }
            }
        }
    }

    @ViewBuilder
    private var statusContent: some View {
        let timerFontSize: CGFloat = isMultiBaby ? 40 : 54
        let awakeFontSize: CGFloat = isMultiBaby ? 24 : 30

        if let activeSleep {
            if activeSleep.isPaused {
                VStack(alignment: .leading, spacing: 4) {
                    Text(SleepFormatting.formatLiveTimer(duration: activeSleep.duration()))
                        .font(.system(size: timerFontSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(accent.color.opacity(0.65))
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let pausedAt = activeSleep.pausedAt {
                        Text("Paused at \(pausedAt.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(SlumberTheme.textSecondary)
                    }
                }
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(SleepFormatting.formatLiveTimer(duration: activeSleep.duration(at: context.date)))
                            .font(.system(size: timerFontSize, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(accent.color)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if isMultiBaby {
                            Text("Started \(activeSleep.startTime.formatted(date: .omitted, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        }
                    }
                }
            }
        } else {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                VStack(alignment: .leading, spacing: 4) {
                    if let lastEnd = lastCompletedSleep?.endTime {
                        Text("Awake for \(SleepFormatting.formatDuration(context.date.timeIntervalSince(lastEnd)))")
                            .font(.system(size: awakeFontSize, weight: .bold, design: .rounded))
                            .foregroundStyle(SlumberTheme.textPrimary)

                        Text("Last woke at \(lastEnd.formatted(date: .omitted, time: .shortened))")
                            .font(isMultiBaby ? .caption : .subheadline)
                            .foregroundStyle(SlumberTheme.textSecondary)
                    } else {
                        Text("Ready to track")
                            .font(.system(size: awakeFontSize, weight: .bold, design: .rounded))
                            .foregroundStyle(SlumberTheme.textPrimary)

                        Text("Tap below when \(baby.hasName ? baby.trimmedName : "baby") falls asleep")
                            .font(isMultiBaby ? .caption : .subheadline)
                            .foregroundStyle(SlumberTheme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var inlinePredictionStrip: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            if let prediction = SleepPredictionEngine.predict(
                from: events,
                birthDate: baby.birthDate,
                referenceDate: context.date
            ) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent.color)

                    Text(SleepPredictionCopy.inlineSummary(for: prediction, at: context.date))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(SlumberTheme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(SlumberTheme.elevatedControl)
                )
            }
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        let buttonHeight: CGFloat = isMultiBaby ? 52 : 64
        let cornerRadius: CGFloat = isMultiBaby ? 15 : 18
        let buttonFont: Font = isMultiBaby ? .headline.weight(.bold) : .title3.weight(.bold)

        if let activeSleep {
            HStack(spacing: 10) {
                Button(action: onTogglePause) {
                    HStack(spacing: 7) {
                        Image(systemName: activeSleep.isPaused ? "play.fill" : "pause.fill")
                            .font(isMultiBaby ? .subheadline.weight(.semibold) : .title3.weight(.semibold))
                        Text(activeSleep.isPaused ? "Resume" : "Pause")
                            .font(buttonFont)
                    }
                    .foregroundStyle(activeSleep.isPaused ? SlumberTheme.background : accent.color)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: buttonHeight)
                    .background(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(activeSleep.isPaused ? accent.color : SlumberTheme.elevatedControl)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                activeSleep.isPaused ? Color.clear : accent.border,
                                lineWidth: 1.5
                            )
                    )
                }
                .buttonStyle(.plain)
                .disabled(isToggling)
                .opacity(isToggling ? 0.65 : 1)
                .sensoryFeedback(.impact(weight: .light), trigger: activeSleep.isPaused)

                Button(action: onToggleSleep) {
                    HStack(spacing: 7) {
                        Image(systemName: "sunrise.fill")
                            .font(isMultiBaby ? .subheadline.weight(.semibold) : .title3.weight(.semibold))
                        Text("Wake Up")
                            .font(buttonFont)
                    }
                    .foregroundStyle(accent.color)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: buttonHeight)
                    .background(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(accent.tint)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(accent.border, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isToggling)
                .opacity(isToggling ? 0.65 : 1)
                .sensoryFeedback(.impact(weight: .medium), trigger: activeSleep.id)
            }
        } else {
            Button(action: onToggleSleep) {
                HStack(spacing: 8) {
                    Image(systemName: "moon.fill")
                        .font(isMultiBaby ? .subheadline.weight(.semibold) : .title3.weight(.semibold))
                    Text("Start Sleep")
                        .font(buttonFont)
                }
                .foregroundStyle(SlumberTheme.background)
                .frame(maxWidth: .infinity)
                .frame(minHeight: buttonHeight)
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(accent.color)
                )
            }
            .buttonStyle(.plain)
            .disabled(isToggling)
            .opacity(isToggling ? 0.65 : 1)
            .sensoryFeedback(.impact(weight: .medium), trigger: activeSleep?.id)
        }
    }
}

// MARK: - Prediction Copy Helpers

private enum SleepPredictionCopy {
    static func title(for prediction: SleepPrediction) -> String {
        switch prediction.state {
        case let .nextSleep(_, _, _, _, isBedtime):
            return isBedtime ? "Estimated Bedtime" : "Next Nap"
        case .expectedWake:
            return "Expected Wake"
        }
    }

    static func windowRange(start: Date, end: Date) -> String {
        "\(start.formatted(date: .omitted, time: .shortened))–\(end.formatted(date: .omitted, time: .shortened))"
    }

    static func relativeCountdown(to target: Date, windowStart: Date, windowEnd: Date, at now: Date) -> String {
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

    static func inlineSummary(for prediction: SleepPrediction, at now: Date) -> String {
        let label = title(for: prediction)
        switch prediction.state {
        case let .nextSleep(windowStart, windowEnd, targetTime, _, _):
            let time = targetTime.formatted(date: .omitted, time: .shortened)
            let countdown = relativeCountdown(to: targetTime, windowStart: windowStart, windowEnd: windowEnd, at: now)
            return "\(label) ~\(time) · \(countdown)"
        case let .expectedWake(windowStart, windowEnd, targetTime, _):
            let time = targetTime.formatted(date: .omitted, time: .shortened)
            let countdown = relativeCountdown(to: targetTime, windowStart: windowStart, windowEnd: windowEnd, at: now)
            return "\(label) ~\(time) · \(countdown)"
        }
    }
}

// MARK: - History Row

private struct SleepHistoryRow: View {
    let event: TrackingEvent
    let babyIndex: Int?
    let showBabyTag: Bool

    private var accent: BabyColor {
        event.baby?.accentColor ?? .amber
    }

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(accent.tint)
                    .frame(width: 42, height: 42)
                Image(systemName: event.isPaused ? "pause.circle.fill" : (event.isActive ? "moon.zzz.fill" : "moon.fill"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent.color)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(timeRangeText)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)

                    if event.isActive {
                        Text(event.isPaused ? "PAUSED" : "LIVE")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(accent.color)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(accent.tint)
                            )
                    }
                }

                HStack(spacing: 6) {
                    if showBabyTag, let baby = event.baby {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(accent.color)
                                .frame(width: 6, height: 6)
                            Text(baby.displayName(fallbackIndex: babyIndex))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(accent.color)
                        }

                        Text("·")
                            .font(.caption)
                            .foregroundStyle(SlumberTheme.textSecondary)
                    }

                    Text(SleepFormatting.relativeDayLabel(for: event.startTime))
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }
            }

            Spacer()

            HStack(spacing: 6) {
                Text(durationText)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(event.isActive ? accent.color : SlumberTheme.textPrimary)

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
                    event.isActive ? accent.border : SlumberTheme.cardBorder,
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
