import SwiftData
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    @Query(sort: \Baby.createdAt, order: .forward)
    private var fetchedBabies: [Baby]

    @State private var babyOrder: [UUID] = BabyProfileStore.babyDisplayOrder

    private var babies: [Baby] {
        BabyProfileStore.ordered(fetchedBabies, using: babyOrder)
    }

    @Query(sort: \TrackingEvent.startTime, order: .reverse)
    private var allEvents: [TrackingEvent]

    @State private var selectedEvent: TrackingEvent?
    @State private var profileSheetBabyID: UUID?
    @State private var showBabyProfile = false
    @State private var togglingBabyIDs: Set<UUID> = []
    @State private var historyFilter: HistoryFilter = .all
    @State private var pendingPumpEventIDByBabyID: [UUID: UUID] = [:]
    @State private var pumpLeftDraftByBabyID: [UUID: Int] = [:]
    @State private var pumpRightDraftByBabyID: [UUID: Int] = [:]
    @State private var adjustingBottleBabyIDs: Set<UUID> = []
    @State private var bottleDraftByBabyID: [UUID: Int] = [:]
    @State private var volumeUnit: VolumeUnit = BabyProfileStore.volumeUnit
    @State private var errorMessage: String?
    @State private var lastRefreshDate = Date()
    @State private var notificationSettingsRevision = 0
    @State private var showNotificationDeniedAlert = false
    private let cloudSync = CloudKitSyncManager.shared

    private enum HistoryFilter: String, CaseIterable, Identifiable {
        case all
        case sleep
        case diaper
        case nursing
        case bottle
        case pump

        var id: String { rawValue }

        var label: String {
            switch self {
            case .all: String(localized: "All")
            case .sleep: String(localized: "Sleep")
            case .diaper: String(localized: "Diaper")
            case .nursing: String(localized: "Nursing")
            case .bottle: String(localized: "Bottle")
            case .pump: String(localized: "Pump")
            }
        }
    }

    private var isMultiBaby: Bool {
        babies.count > 1
    }

    private var primaryBaby: Baby? {
        babies.first
    }

    private func isLoading(_ baby: Baby) -> Bool {
        cloudSync.isAwaitingInitialRefresh(for: baby)
    }

    private func isLoading(event: TrackingEvent) -> Bool {
        let targetBaby = event.baby ?? (babies.count <= 1 ? primaryBaby : nil)
        guard let targetBaby else { return false }
        return isLoading(targetBaby)
    }

    private var refreshedEvents: [TrackingEvent] {
        // Reading lastRefreshDate ensures scenePhase foregrounding re-evaluates derived state.
        _ = lastRefreshDate
        return allEvents.filter { !$0.isDetachedOrDeleted }
    }

    private var sleepEvents: [TrackingEvent] {
        refreshedEvents.filter { $0.type == .sleep }
    }

    private var showDiaperFilter: Bool {
        babies.contains(where: \.trackDiapers) || refreshedEvents.contains { $0.type == .diaper }
    }

    private var showNursingFilter: Bool {
        babies.contains(where: \.trackNursing) || refreshedEvents.contains { $0.type == .nursing }
    }

    private var showBottleFilter: Bool {
        babies.contains(where: \.trackBottle) || refreshedEvents.contains { $0.type == .bottle }
    }

    private var showPumpFilter: Bool {
        babies.contains(where: \.trackPumping) || refreshedEvents.contains { $0.type == .pump }
    }

    private var hasExtraTrackers: Bool {
        showDiaperFilter || showNursingFilter || showBottleFilter || showPumpFilter
    }

    private var availableHistoryFilters: [HistoryFilter] {
        var filters: [HistoryFilter] = [.all, .sleep]
        if showDiaperFilter { filters.append(.diaper) }
        if showNursingFilter { filters.append(.nursing) }
        if showBottleFilter { filters.append(.bottle) }
        if showPumpFilter { filters.append(.pump) }
        return filters
    }

    private var displayedHistoryEvents: [TrackingEvent] {
        switch historyFilter {
        case .all:
            return hasExtraTrackers ? refreshedEvents : sleepEvents
        case .sleep:
            return sleepEvents
        case .diaper:
            return refreshedEvents.filter { $0.type == .diaper }
        case .nursing:
            return refreshedEvents.filter { $0.type == .nursing }
        case .bottle:
            return refreshedEvents.filter { $0.type == .bottle }
        case .pump:
            return refreshedEvents.filter { $0.type == .pump }
        }
    }

    private func events(ofType type: EventType, for baby: Baby) -> [TrackingEvent] {
        let matchingType = refreshedEvents.filter { $0.type == type }
        if babies.count <= 1 {
            return matchingType
        }
        return matchingType.filter { $0.baby?.id == baby.id }
    }

    private func sleepEvents(for baby: Baby) -> [TrackingEvent] {
        events(ofType: .sleep, for: baby)
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(babies.enumerated()), id: \.element.id) { index, baby in
                    let babySleepEvents = sleepEvents(for: baby)
                    let babyDiaperEvents = events(ofType: .diaper, for: baby)
                    let babyNursingEvents = events(ofType: .nursing, for: baby)
                    let babyBottleEvents = events(ofType: .bottle, for: baby)
                    let babyPumpEvents = events(ofType: .pump, for: baby)
                    let pendingPump = pendingPumpEventIDByBabyID[baby.id].flatMap { pendingID in
                        babyPumpEvents.first { $0.id == pendingID }
                    }
                    BabyHeroCard(
                        baby: baby,
                        fallbackIndex: index,
                        isMultiBaby: isMultiBaby,
                        events: babySleepEvents,
                        diaperEvents: babyDiaperEvents,
                        nursingEvents: babyNursingEvents,
                        bottleEvents: babyBottleEvents,
                        pumpEvents: babyPumpEvents,
                        pendingPumpEvent: pendingPump,
                        pumpLeftDraft: Binding(
                            get: { pumpLeftDraftByBabyID[baby.id] ?? BabyProfileStore.lastPumpLeftMl },
                            set: { pumpLeftDraftByBabyID[baby.id] = $0 }
                        ),
                        pumpRightDraft: Binding(
                            get: { pumpRightDraftByBabyID[baby.id] ?? BabyProfileStore.lastPumpRightMl },
                            set: { pumpRightDraftByBabyID[baby.id] = $0 }
                        ),
                        isAdjustingBottle: adjustingBottleBabyIDs.contains(baby.id),
                        bottleDraft: Binding(
                            get: { bottleDraftByBabyID[baby.id] ?? BabyProfileStore.lastBottleMl },
                            set: { bottleDraftByBabyID[baby.id] = $0 }
                        ),
                        volumeUnit: volumeUnit,
                        isToggling: togglingBabyIDs.contains(baby.id),
                        isLoading: isLoading(baby),
                        onToggleSleep: {
                            Task {
                                await toggleSleep(for: baby)
                            }
                        },
                        onResumeLastSleep: {
                            Task {
                                await resumeLastSleep(for: baby)
                            }
                        },
                        onLogDiaper: { kind in
                            logDiaper(kind, for: baby)
                        },
                        onLogNursing: { side in
                            logNursing(side, for: baby)
                        },
                        onQuickLogBottle: {
                            logBottle(BabyProfileStore.lastBottleMl, for: baby)
                        },
                        onOpenBottleAdjust: {
                            bottleDraftByBabyID[baby.id] = BabyProfileStore.lastBottleMl
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                _ = adjustingBottleBabyIDs.insert(baby.id)
                            }
                        },
                        onSaveBottleAdjust: {
                            let ml = bottleDraftByBabyID[baby.id] ?? BabyProfileStore.lastBottleMl
                            logBottle(ml, for: baby)
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                _ = adjustingBottleBabyIDs.remove(baby.id)
                            }
                        },
                        onCancelBottleAdjust: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                _ = adjustingBottleBabyIDs.remove(baby.id)
                            }
                        },
                        onTogglePump: {
                            Task {
                                await togglePump(for: baby)
                            }
                        },
                        onSavePumpVolume: {
                            savePendingPumpVolume(for: baby)
                        },
                        onSkipPumpVolume: {
                            skipPendingPumpVolume(for: baby)
                        },
                        isSleepAlertEnabled: isSleepAlertEnabled(for: baby),
                        onToggleSleepAlert: {
                            toggleSleepWindowAlert(for: baby)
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
            .refreshable {
                await cloudSync.forceFullSync()
                await refreshExternalChanges()
                applyPendingPumpVolumes()
            }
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
            .sheet(isPresented: $showBabyProfile, onDismiss: {
                volumeUnit = BabyProfileStore.volumeUnit
                babyOrder = BabyProfileStore.babyDisplayOrder
                lastRefreshDate = Date()
            }) {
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
            .alert("Notifications Disabled", isPresented: $showNotificationDeniedAlert) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Enable notifications for Slumber in iOS Settings to get a quiet alert when a sleep window opens.")
            }
            .task {
                _ = try? TrackingManager.shared.fetchBabies()
                applyPendingPumpVolumes()
            }
            .onReceive(NotificationCenter.default.publisher(for: .slumberNotificationSettingsDidChange)) { _ in
                notificationSettingsRevision += 1
            }
            .onReceive(NotificationCenter.default.publisher(for: .slumberBabyOrderDidChange)) { _ in
                babyOrder = BabyProfileStore.babyDisplayOrder
            }
            .onReceive(NotificationCenter.default.publisher(for: .slumberPendingPumpVolumeDidChange)) { _ in
                Task {
                    await refreshExternalChanges()
                    applyPendingPumpVolumes()
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    volumeUnit = BabyProfileStore.volumeUnit
                    babyOrder = BabyProfileStore.babyDisplayOrder
                    Task {
                        await refreshExternalChanges()
                        applyPendingPumpVolumes()
                        cloudSync.handleSceneDidBecomeActive()
                        await SleepNotificationManager.shared.rescheduleAll()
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

    private func isSleepAlertEnabled(for baby: Baby) -> Bool {
        _ = notificationSettingsRevision
        return SleepNotificationManager.shared.isEnabled(for: baby.id)
    }

    private func toggleSleepWindowAlert(for baby: Baby) {
        let babyID = baby.id
        if SleepNotificationManager.shared.isEnabled(for: babyID) {
            SleepNotificationManager.shared.setEnabled(false, for: babyID)
            SleepNotificationManager.shared.cancelNotifications(for: babyID)
            return
        }

        Task {
            let status = await SleepNotificationManager.shared.authorizationStatus()
            switch status {
            case .authorized, .provisional, .ephemeral:
                SleepNotificationManager.shared.setEnabled(true, for: babyID)
                await SleepNotificationManager.shared.reschedule(forBabyID: babyID)
            case .notDetermined:
                let granted = await SleepNotificationManager.shared.requestAuthorization()
                if granted {
                    SleepNotificationManager.shared.setEnabled(true, for: babyID)
                    await SleepNotificationManager.shared.reschedule(forBabyID: babyID)
                }
            case .denied:
                showNotificationDeniedAlert = true
            @unknown default:
                break
            }
        }
    }

    private func singleBabyPredictionCard(for baby: Baby) -> some View {
        let accent = baby.accentColor
        let loading = isLoading(baby)
        return TimelineView(.periodic(from: .now, by: 60)) { context in
            if let prediction = SleepPredictionEngine.predict(
                from: sleepEvents(for: baby),
                birthDate: baby.birthDate,
                referenceDate: context.date
            ) {
                populatedPredictionCard(prediction, baby: baby, accent: accent, referenceDate: context.date)
                    .slumberSkeleton(loading)
            } else {
                emptyPredictionCard(for: baby)
                    .slumberSkeleton(loading)
            }
        }
    }

    private func populatedPredictionCard(
        _ prediction: SleepPrediction,
        baby: Baby,
        accent: BabyColor,
        referenceDate: Date
    ) -> some View {
        let alertEnabled = isSleepAlertEnabled(for: baby)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent.color)

                Text(SleepPredictionCopy.title(for: prediction))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary)

                Spacer()

                Button {
                    toggleSleepWindowAlert(for: baby)
                } label: {
                    Image(systemName: alertEnabled ? "bell.fill" : "bell")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(alertEnabled ? accent.color : SlumberTheme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(alertEnabled ? accent.tint : SlumberTheme.elevatedControl)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(alertEnabled ? "Sleep window alert on" : "Enable sleep window alert")
                .accessibilityHint("Toggles a silent notification when the sleep window opens.")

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

                let durationNote = isBedtime
                    ? String(localized: "Night")
                    : String(localized: "Est. \(SleepFormatting.formatDuration(expectedDuration))")
                Text("\(SleepPredictionCopy.windowRange(start: windowStart, end: windowEnd)) · \(durationNote) · Wake window ~\(SleepFormatting.formatDuration(prediction.typicalWakeWindow))")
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

                if isNightSleep {
                    Text("\(SleepPredictionCopy.windowRange(start: windowStart, end: windowEnd)) · Typical night")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                } else {
                    Text("\(SleepPredictionCopy.windowRange(start: windowStart, end: windowEnd)) · Typical nap ~\(SleepFormatting.formatDuration(prediction.typicalNapDuration))")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }

            case let .stale(lastSleepEnd):
                Text("Log a sleep to resume")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(SlumberTheme.textPrimary)

                Text("Last sleep \(SleepFormatting.relativeTimePhrase(for: lastSleepEnd, relativeTo: referenceDate)) · Wake window ~\(SleepFormatting.formatDuration(prediction.typicalWakeWindow))")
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
                            let diaperCounts = todayDiaperCounts(for: events(ofType: .diaper, for: baby), at: context.date)
                            let nursingCount = todayNursingCount(for: events(ofType: .nursing, for: baby), at: context.date)
                            let bottleMl = todayBottleMl(for: events(ofType: .bottle, for: baby), at: context.date)
                            let pumpedMl = todayPumpedMl(for: events(ofType: .pump, for: baby), at: context.date)

                            VStack(alignment: .leading, spacing: 6) {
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
                                        .slumberSkeleton(isLoading(baby))

                                    Text("· \(summary.sessionCount) sessions")
                                        .font(.caption)
                                        .foregroundStyle(SlumberTheme.textSecondary)
                                        .slumberSkeleton(isLoading(baby))
                                }

                                if baby.hasQuickTrackers {
                                    HStack(spacing: 12) {
                                        if baby.trackDiapers {
                                            HStack(spacing: 4) {
                                                DiaperIconView(kind: .wet, size: 10)
                                                Text("\(diaperCounts.wet)W · \(diaperCounts.dirty)D")
                                                    .font(.caption.weight(.medium))
                                                    .monospacedDigit()
                                                    .foregroundStyle(SlumberTheme.textSecondary)
                                            }
                                        }

                                        if baby.trackNursing {
                                            HStack(spacing: 4) {
                                                Image(systemName: "heart.fill")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundStyle(QuickTrackerPalette.nursing)
                                                Text("\(nursingCount)")
                                                    .font(.caption.weight(.medium))
                                                    .monospacedDigit()
                                                    .foregroundStyle(SlumberTheme.textSecondary)
                                            }
                                        }

                                        if baby.trackBottle {
                                            HStack(spacing: 4) {
                                                BabyBottleIconView(size: 10)
                                                Text(volumeUnit.format(ml: bottleMl))
                                                    .font(.caption.weight(.medium))
                                                    .monospacedDigit()
                                                    .foregroundStyle(SlumberTheme.textSecondary)
                                            }
                                        }

                                        if baby.trackPumping {
                                            HStack(spacing: 4) {
                                                Image(systemName: "waterbottle.fill")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundStyle(QuickTrackerPalette.pump)
                                                Text(volumeUnit.format(ml: pumpedMl))
                                                    .font(.caption.weight(.medium))
                                                    .monospacedDigit()
                                                    .foregroundStyle(SlumberTheme.textSecondary)
                                            }
                                        }
                                    }
                                    .padding(.leading, 19)
                                    .slumberSkeleton(isLoading(baby))
                                }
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
                    let tracksDiapers = primaryBaby?.trackDiapers ?? false
                    let tracksNursing = primaryBaby?.trackNursing ?? false
                    let tracksBottle = primaryBaby?.trackBottle ?? false
                    let tracksPumping = primaryBaby?.trackPumping ?? false
                    let enabledExtraCount = (tracksDiapers ? 1 : 0) + (tracksNursing ? 1 : 0) + (tracksBottle ? 1 : 0) + (tracksPumping ? 1 : 0)

                    if enabledExtraCount == 0 {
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
                        .slumberSkeleton(primaryBaby.map(isLoading) ?? false)
                    } else {
                        let diaperCounts = todayDiaperCounts(
                            for: primaryBaby.map { events(ofType: .diaper, for: $0) } ?? [],
                            at: context.date
                        )
                        let nursingCount = todayNursingCount(
                            for: primaryBaby.map { events(ofType: .nursing, for: $0) } ?? [],
                            at: context.date
                        )
                        let bottleMl = todayBottleMl(
                            for: primaryBaby.map { events(ofType: .bottle, for: $0) } ?? [],
                            at: context.date
                        )
                        let pumpedMl = todayPumpedMl(
                            for: primaryBaby.map { events(ofType: .pump, for: $0) } ?? [],
                            at: context.date
                        )

                        let columnCount = enabledExtraCount == 2 ? 3 : 2
                        let columns = Array(repeating: GridItem(.flexible(), spacing: enabledExtraCount == 2 ? 8 : 10), count: columnCount)
                        let compact = enabledExtraCount >= 2

                        LazyVGrid(columns: columns, spacing: 10) {
                            summaryStatTile(
                                title: "Total Sleep",
                                value: SleepFormatting.formatDuration(summary.totalDuration),
                                icon: "bed.double.fill",
                                accent: accent,
                                compact: compact
                            )

                            if tracksDiapers {
                                summaryStatTile(
                                    title: "Diapers",
                                    value: String(localized: "\(diaperCounts.wet)W · \(diaperCounts.dirty)D"),
                                    icon: "drop.fill",
                                    accent: QuickTrackerPalette.wet,
                                    compact: compact
                                )
                            }

                            if tracksNursing {
                                summaryStatTile(
                                    title: "Nursing",
                                    value: "\(nursingCount)",
                                    icon: "heart.fill",
                                    accent: QuickTrackerPalette.nursing,
                                    compact: compact
                                )
                            }

                            if tracksBottle {
                                summaryBottleStatTile(
                                    value: volumeUnit.format(ml: bottleMl),
                                    compact: compact
                                )
                            }

                            if tracksPumping {
                                summaryStatTile(
                                    title: "Pumped",
                                    value: volumeUnit.format(ml: pumpedMl),
                                    icon: "waterbottle.fill",
                                    accent: QuickTrackerPalette.pump,
                                    compact: compact
                                )
                            }
                        }
                        .slumberSkeleton(primaryBaby.map(isLoading) ?? false)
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

    private func summaryStatTile(
        title: LocalizedStringKey,
        value: String,
        icon: String,
        accent: Color,
        compact: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SlumberTheme.textSecondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.system(size: compact ? 18 : 26, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(SlumberTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? 11 : 14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(SlumberTheme.elevatedControl)
        )
    }

    private func summaryBottleStatTile(value: String, compact: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(spacing: 5) {
                BabyBottleIconView(size: 11)
                Text("Bottle")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(SlumberTheme.textSecondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.system(size: compact ? 18 : 26, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(SlumberTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? 11 : 14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(SlumberTheme.elevatedControl)
        )
    }

    // MARK: - Recent History

    private var recentHistoryHeader: some View {
        HStack(spacing: 8) {
            Text("Recent History")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SlumberTheme.textSecondary)

            Spacer(minLength: 8)

            if hasExtraTrackers {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(availableHistoryFilters) { filter in
                            let isSelected = historyFilter == filter
                            Button {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    historyFilter = filter
                                }
                            } label: {
                                Text(filter.label)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(isSelected ? SlumberTheme.background : SlumberTheme.textSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(isSelected ? SlumberTheme.amber : SlumberTheme.elevatedControl)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var recentHistoryRows: some View {
        let eventsToDisplay = displayedHistoryEvents
        let isEmptyAndLoading = eventsToDisplay.isEmpty && babies.contains(where: isLoading)
        if isEmptyAndLoading {
            VStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { _ in
                    HStack(spacing: 12) {
                        Circle()
                            .fill(SlumberTheme.elevatedControl)
                            .frame(width: 34, height: 34)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(verbatim: "Sleep Session")
                                .font(.subheadline.weight(.semibold))
                            Text(verbatim: "Today · 1h 20m")
                                .font(.caption)
                        }
                        Spacer()
                        Text(verbatim: "1h 20m")
                            .font(.subheadline.weight(.bold))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(SlumberTheme.cardBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(SlumberTheme.cardBorder, lineWidth: 1)
                    )
                }
            }
            .slumberSkeleton(true)
            .slumberListRow(insets: EdgeInsets(top: 5, leading: 16, bottom: 32, trailing: 16))
        } else if eventsToDisplay.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: historyFilter == .diaper ? "drop" : (historyFilter == .nursing ? "heart" : (historyFilter == .pump ? "waterbottle" : "moon.zzz")))
                    .font(.title)
                    .foregroundStyle(SlumberTheme.amber.opacity(0.6))
                Text(historyFilter == .all || historyFilter == .sleep ? "No sleep sessions yet" : "No \(historyFilter.label.lowercased()) logs yet")
                    .font(.headline)
                    .foregroundStyle(SlumberTheme.textPrimary)
                Text(historyFilter == .all || historyFilter == .sleep
                     ? "Tap Start Sleep above to log your first session."
                     : "Use the quick controls above to log one in a tap.")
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
            ForEach(eventsToDisplay) { event in
                let isLast = event.id == eventsToDisplay.last?.id
                let babyIndex = babies.firstIndex(where: { $0.id == event.baby?.id })
                let eventLoading = isLoading(event: event)
                Button {
                    selectedEvent = event
                } label: {
                    EventHistoryRow(
                        event: event,
                        babyIndex: babyIndex,
                        showBabyTag: isMultiBaby,
                        volumeUnit: volumeUnit
                    )
                }
                .buttonStyle(.plain)
                .slumberSkeleton(eventLoading)
                .slumberListRow(
                    insets: EdgeInsets(top: 5, leading: 16, bottom: isLast ? 32 : 5, trailing: 16)
                )
                .swipeActions(edge: .trailing, allowsFullSwipe: !eventLoading) {
                    if !eventLoading {
                        Button(role: .destructive) {
                            Task {
                                await deleteEvent(event)
                            }
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(SlumberTheme.destructive)
                    }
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
            WidgetCenter.shared.reloadTimelines(ofKind: "SleepTrackerWidget")
            ControlCenter.shared.reloadAllControls()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func resumeLastSleep(for baby: Baby) async {
        guard !togglingBabyIDs.contains(baby.id) else { return }
        togglingBabyIDs.insert(baby.id)
        defer { togglingBabyIDs.remove(baby.id) }

        do {
            try await TrackingManager.shared.resumeLatestSleep(for: baby.id)
            WidgetCenter.shared.reloadTimelines(ofKind: "SleepTrackerWidget")
            ControlCenter.shared.reloadAllControls()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func logDiaper(_ kind: DiaperKind, for baby: Baby) {
        do {
            _ = try TrackingManager.shared.logDiaper(kind: kind, for: baby.id)
            WidgetCenter.shared.reloadAllTimelines()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func logNursing(_ side: NursingSide, for baby: Baby) {
        do {
            _ = try TrackingManager.shared.logNursing(side: side, for: baby.id)
            WidgetCenter.shared.reloadAllTimelines()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func logBottle(_ volumeMl: Int, for baby: Baby) {
        do {
            _ = try TrackingManager.shared.logBottle(volumeMl: volumeMl, for: baby.id)
            WidgetCenter.shared.reloadAllTimelines()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func togglePump(for baby: Baby) async {
        do {
            let hadActivePump = events(ofType: .pump, for: baby).contains { $0.isActive }
            let event = try await TrackingManager.shared.toggleEvent(type: .pump, for: baby.id)
            if hadActivePump {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    pumpLeftDraftByBabyID[baby.id] = BabyProfileStore.lastPumpLeftMl
                    pumpRightDraftByBabyID[baby.id] = BabyProfileStore.lastPumpRightMl
                    pendingPumpEventIDByBabyID[baby.id] = event.id
                }
            } else {
                pendingPumpEventIDByBabyID.removeValue(forKey: baby.id)
            }
            WidgetCenter.shared.reloadAllTimelines()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func savePendingPumpVolume(for baby: Baby) {
        guard let eventID = pendingPumpEventIDByBabyID[baby.id],
              let event = refreshedEvents.first(where: { $0.id == eventID }) else {
            pendingPumpEventIDByBabyID.removeValue(forKey: baby.id)
            return
        }
        let left = pumpLeftDraftByBabyID[baby.id] ?? BabyProfileStore.lastPumpLeftMl
        let right = pumpRightDraftByBabyID[baby.id] ?? BabyProfileStore.lastPumpRightMl
        do {
            try TrackingManager.shared.updatePumpVolumes(event, leftMl: left, rightMl: right)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                _ = pendingPumpEventIDByBabyID.removeValue(forKey: baby.id)
            }
            WidgetCenter.shared.reloadAllTimelines()
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func skipPendingPumpVolume(for baby: Baby) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            _ = pendingPumpEventIDByBabyID.removeValue(forKey: baby.id)
        }
    }

    private func deleteEvent(_ event: TrackingEvent) async {
        do {
            if let babyID = event.baby?.id, pendingPumpEventIDByBabyID[babyID] == event.id {
                pendingPumpEventIDByBabyID.removeValue(forKey: babyID)
            }
            let wasSleep = event.type == .sleep
            try await TrackingManager.shared.deleteEvent(event)
            WidgetCenter.shared.reloadAllTimelines()
            if wasSleep {
                ControlCenter.shared.reloadAllControls()
            }
            lastRefreshDate = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func todayDiaperCounts(
        for events: [TrackingEvent],
        at referenceDate: Date
    ) -> (wet: Int, dirty: Int) {
        let calendar = Calendar.current
        var wet = 0
        var dirty = 0
        for event in events where calendar.isDate(event.startTime, inSameDayAs: referenceDate) {
            switch event.diaperKind ?? .wet {
            case .wet:
                wet += 1
            case .dirty:
                dirty += 1
            case .both:
                wet += 1
                dirty += 1
            }
        }
        return (wet, dirty)
    }

    private func todayNursingCount(
        for events: [TrackingEvent],
        at referenceDate: Date
    ) -> Int {
        let calendar = Calendar.current
        return events.filter { calendar.isDate($0.startTime, inSameDayAs: referenceDate) }.count
    }

    private func todayBottleMl(
        for events: [TrackingEvent],
        at referenceDate: Date
    ) -> Int {
        let calendar = Calendar.current
        return events
            .filter { calendar.isDate($0.startTime, inSameDayAs: referenceDate) }
            .compactMap(\.bottleMl)
            .reduce(0, +)
    }

    private func todayPumpedMl(
        for events: [TrackingEvent],
        at referenceDate: Date
    ) -> Int {
        let calendar = Calendar.current
        return events
            .filter { calendar.isDate($0.startTime, inSameDayAs: referenceDate) }
            .compactMap(\.pumpTotalMl)
            .reduce(0, +)
    }

    private func applyPendingPumpVolumes() {
        let pending = BabyProfileStore.consumePendingPumpVolumes()
        guard !pending.isEmpty else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
            for (babyID, eventID) in pending {
                pumpLeftDraftByBabyID[babyID] = BabyProfileStore.lastPumpLeftMl
                pumpRightDraftByBabyID[babyID] = BabyProfileStore.lastPumpRightMl
                pendingPumpEventIDByBabyID[babyID] = eventID
            }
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
            let intervals = event.pauseIntervals
            if !intervals.isEmpty {
                var hadOverlap = false
                for segment in event.asleepSegments(at: referenceDate) {
                    let overlapStart = max(segment.start, startOfToday)
                    let overlapEnd = min(segment.end, referenceDate)
                    if overlapEnd > overlapStart {
                        totalDuration += overlapEnd.timeIntervalSince(overlapStart)
                        hadOverlap = true
                    }
                }
                if hadOverlap || Calendar.current.isDate(event.startTime, inSameDayAs: referenceDate) {
                    sessionCount += 1
                }
            } else {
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
    let diaperEvents: [TrackingEvent]
    let nursingEvents: [TrackingEvent]
    let bottleEvents: [TrackingEvent]
    let pumpEvents: [TrackingEvent]
    let pendingPumpEvent: TrackingEvent?
    @Binding var pumpLeftDraft: Int
    @Binding var pumpRightDraft: Int
    let isAdjustingBottle: Bool
    @Binding var bottleDraft: Int
    let volumeUnit: VolumeUnit
    let isToggling: Bool
    let isLoading: Bool
    let onToggleSleep: () -> Void
    let onResumeLastSleep: () -> Void
    let onLogDiaper: (DiaperKind) -> Void
    let onLogNursing: (NursingSide) -> Void
    let onQuickLogBottle: () -> Void
    let onOpenBottleAdjust: () -> Void
    let onSaveBottleAdjust: () -> Void
    let onCancelBottleAdjust: () -> Void
    let onTogglePump: () -> Void
    let onSavePumpVolume: () -> Void
    let onSkipPumpVolume: () -> Void
    let isSleepAlertEnabled: Bool
    let onToggleSleepAlert: () -> Void
    let onOpenProfile: () -> Void

    @State private var flashedDiaperKind: DiaperKind?
    @State private var diaperHapticTrigger = 0
    @State private var flashedNursingSide: NursingSide?
    @State private var nursingHapticTrigger = 0
    @State private var flashedBottle = false
    @State private var bottleHapticTrigger = 0

    private var accent: BabyColor {
        baby.accentColor
    }

    private var activeSleep: TrackingEvent? {
        events.first { $0.isActive }
    }

    private var lastCompletedSleep: TrackingEvent? {
        events.first { !$0.isActive }
    }

    private var activePump: TrackingEvent? {
        pumpEvents.first { $0.isActive }
    }

    private var lastCompletedPump: TrackingEvent? {
        pumpEvents.first { !$0.isActive }
    }

    private var lastDiaper: TrackingEvent? {
        diaperEvents.first
    }

    private var lastNursing: TrackingEvent? {
        nursingEvents.first
    }

    private var lastBottle: TrackingEvent? {
        bottleEvents.first
    }

    private var shouldShowQuickTrackers: Bool {
        baby.hasQuickTrackers || activePump != nil || pendingPumpEvent != nil || isAdjustingBottle
    }

    private var statusIcon: String {
        activeSleep == nil ? "sun.horizon.fill" : "moon.zzz.fill"
    }

    private var statusLabel: String {
        activeSleep == nil ? String(localized: "Awake") : String(localized: "Sleeping")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isMultiBaby ? 14 : 20) {
            cardHeader

            statusContent
                .slumberSkeleton(isLoading)

            if isMultiBaby {
                inlinePredictionStrip
                    .slumberSkeleton(isLoading)
            }

            actionButtons
                .slumberSkeleton(isLoading)

            if shouldShowQuickTrackers {
                quickTrackersSection
                    .slumberSkeleton(isLoading)
            }
        }
        .padding(isMultiBaby ? 16 : 20)
        .background(
            RoundedRectangle(cornerRadius: isMultiBaby ? 22 : 24, style: .continuous)
                .fill(SlumberTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: isMultiBaby ? 22 : 24, style: .continuous)
                .strokeBorder(
                    (!isLoading && activeSleep != nil) ? accent.border : SlumberTheme.cardBorder,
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
                .slumberSkeleton(isLoading)
            } else {
                Image(systemName: statusIcon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(accent.color)
                    .slumberSkeleton(isLoading)

                if baby.hasName {
                    Text(baby.trimmedName)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(accent.color)
                        .lineLimit(1)
                    Text("·")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(accent.color.opacity(0.6))
                        .slumberSkeleton(isLoading)
                }

                Text(statusLabel)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(accent.color)
                    .lineLimit(1)
                    .slumberSkeleton(isLoading)

                Spacer()

                if let activeSleep {
                    Text("Started \(activeSleep.startTime.formatted(date: .omitted, time: .shortened))")
                        .font(.subheadline)
                        .foregroundStyle(SlumberTheme.textSecondary)
                        .slumberSkeleton(isLoading)
                }
            }
        }
    }

    @ViewBuilder
    private var statusContent: some View {
        let timerFontSize: CGFloat = isMultiBaby ? 40 : 54
        let awakeFontSize: CGFloat = isMultiBaby ? 24 : 30

        if let activeSleep {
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
        } else {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                VStack(alignment: .leading, spacing: 4) {
                    if let lastEnd = lastCompletedSleep?.endTime {
                        if SleepPredictionEngine.isAwakeDurationStale(since: lastEnd, at: context.date) {
                            Text("Ready to track")
                                .font(.system(size: awakeFontSize, weight: .bold, design: .rounded))
                                .foregroundStyle(SlumberTheme.textPrimary)

                            Text("Last sleep \(SleepFormatting.relativeTimePhrase(for: lastEnd, relativeTo: context.date))")
                                .font(isMultiBaby ? .caption : .subheadline)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        } else {
                            Text("Awake for \(SleepFormatting.formatDuration(context.date.timeIntervalSince(lastEnd)))")
                                .font(.system(size: awakeFontSize, weight: .bold, design: .rounded))
                                .foregroundStyle(SlumberTheme.textPrimary)

                            Text("Last woke at \(lastEnd.formatted(date: .omitted, time: .shortened))")
                                .font(isMultiBaby ? .caption : .subheadline)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        }
                    } else {
                        Text("Ready to track")
                            .font(.system(size: awakeFontSize, weight: .bold, design: .rounded))
                            .foregroundStyle(SlumberTheme.textPrimary)

                        if baby.hasName {
                            Text("Tap below when \(baby.trimmedName) falls asleep")
                                .font(isMultiBaby ? .caption : .subheadline)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        } else {
                            Text("Tap below when baby falls asleep")
                                .font(isMultiBaby ? .caption : .subheadline)
                                .foregroundStyle(SlumberTheme.textSecondary)
                        }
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

                    Spacer(minLength: 4)

                    Button(action: onToggleSleepAlert) {
                        Image(systemName: isSleepAlertEnabled ? "bell.fill" : "bell")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(isSleepAlertEnabled ? accent.color : SlumberTheme.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isSleepAlertEnabled ? "Sleep window alert on" : "Enable sleep window alert")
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
        } else {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                VStack(spacing: isMultiBaby ? 8 : 10) {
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

                    if let lastCompletedSleep, lastCompletedSleep.canResumeSleep(at: context.date) {
                        Button(action: onResumeLastSleep) {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.uturn.backward.circle.fill")
                                    .font(.caption.weight(.semibold))
                                Text("Resume last sleep")
                                    .font(isMultiBaby ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                                if let endTime = lastCompletedSleep.endTime {
                                    Text("· \(endTime.formatted(date: .omitted, time: .shortened))")
                                        .font(isMultiBaby ? .caption : .subheadline)
                                        .foregroundStyle(SlumberTheme.textSecondary)
                                }
                            }
                            .foregroundStyle(accent.color)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, isMultiBaby ? 9 : 11)
                            .background(
                                RoundedRectangle(cornerRadius: isMultiBaby ? 12 : 14, style: .continuous)
                                    .fill(SlumberTheme.elevatedControl)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: isMultiBaby ? 12 : 14, style: .continuous)
                                    .strokeBorder(accent.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(isToggling)
                        .opacity(isToggling ? 0.65 : 1)
                        .sensoryFeedback(.impact(weight: .light), trigger: lastCompletedSleep.id)
                    }
                }
            }
        }
    }

    // MARK: - Opt-In Quick Trackers (Option A: Inside BabyHeroCard)

    private var quickTrackersSection: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 10) {
                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(height: 1)

                let pumpIsExpanded = pendingPumpEvent != nil || activePump != nil

                VStack(spacing: 10) {
                    // Expanded pump panel (running or volume entry)
                    if let pendingPump = pendingPumpEvent {
                        let durationLabel = SleepFormatting.formatDuration(max(60, pendingPump.duration()))
                        PumpBottleInputView(
                            leftMl: $pumpLeftDraft,
                            rightMl: $pumpRightDraft,
                            unit: volumeUnit,
                            headerTitle: String(localized: "Pump Output · \(durationLabel)"),
                            onSkip: onSkipPumpVolume,
                            onSave: onSavePumpVolume
                        )
                    } else if let runningPump = activePump {
                        activePumpBar(runningPump)
                    }

                    // Expanded single draggable bottle adjuster
                    if isAdjustingBottle {
                        BottleVolumeInputView(
                            volumeMl: $bottleDraft,
                            unit: volumeUnit,
                            headerTitle: String(localized: "Bottle Amount"),
                            onCancel: onCancelBottleAdjust,
                            onSave: onSaveBottleAdjust
                        )
                    }

                    // Resting quick-tracker rows
                    let showIdleBottle = baby.trackBottle && !isAdjustingBottle
                    let showIdlePump = baby.trackPumping && !pumpIsExpanded

                    if baby.trackDiapers && baby.trackNursing {
                        diaperSegmentControl(referenceDate: context.date)
                        if showIdleBottle && showIdlePump {
                            nursingSegmentControl(referenceDate: context.date)
                            HStack(alignment: .bottom, spacing: 8) {
                                bottleSplitPill(referenceDate: context.date)
                                    .frame(maxWidth: .infinity)
                                idlePumpPill(referenceDate: context.date, compact: true)
                                    .frame(width: 112)
                            }
                        } else if showIdleBottle {
                            nursingSegmentControl(referenceDate: context.date)
                            bottleSplitPill(referenceDate: context.date)
                        } else if showIdlePump {
                            HStack(alignment: .bottom, spacing: 8) {
                                nursingSegmentControl(referenceDate: context.date)
                                    .frame(maxWidth: .infinity)
                                idlePumpPill(referenceDate: context.date, compact: true)
                                    .frame(width: 112)
                            }
                        } else {
                            nursingSegmentControl(referenceDate: context.date)
                        }
                    } else if baby.trackDiapers {
                        if showIdleBottle && showIdlePump {
                            diaperSegmentControl(referenceDate: context.date)
                            HStack(alignment: .bottom, spacing: 8) {
                                bottleSplitPill(referenceDate: context.date)
                                    .frame(maxWidth: .infinity)
                                idlePumpPill(referenceDate: context.date, compact: true)
                                    .frame(width: 112)
                            }
                        } else if showIdleBottle {
                            diaperSegmentControl(referenceDate: context.date)
                            bottleSplitPill(referenceDate: context.date)
                        } else if showIdlePump {
                            HStack(alignment: .bottom, spacing: 8) {
                                diaperSegmentControl(referenceDate: context.date)
                                    .frame(maxWidth: .infinity)
                                idlePumpPill(referenceDate: context.date, compact: true)
                                    .frame(width: 118)
                            }
                        } else {
                            diaperSegmentControl(referenceDate: context.date)
                        }
                    } else if baby.trackNursing {
                        if showIdleBottle && showIdlePump {
                            nursingSegmentControl(referenceDate: context.date)
                            HStack(alignment: .bottom, spacing: 8) {
                                bottleSplitPill(referenceDate: context.date)
                                    .frame(maxWidth: .infinity)
                                idlePumpPill(referenceDate: context.date, compact: true)
                                    .frame(width: 112)
                            }
                        } else if showIdleBottle {
                            nursingSegmentControl(referenceDate: context.date)
                            bottleSplitPill(referenceDate: context.date)
                        } else if showIdlePump {
                            HStack(alignment: .bottom, spacing: 8) {
                                nursingSegmentControl(referenceDate: context.date)
                                    .frame(maxWidth: .infinity)
                                idlePumpPill(referenceDate: context.date, compact: true)
                                    .frame(width: 118)
                            }
                        } else {
                            nursingSegmentControl(referenceDate: context.date)
                        }
                    } else {
                        if showIdleBottle && showIdlePump {
                            HStack(alignment: .bottom, spacing: 8) {
                                bottleSplitPill(referenceDate: context.date)
                                    .frame(maxWidth: .infinity)
                                idlePumpPill(referenceDate: context.date, compact: true)
                                    .frame(width: 118)
                            }
                        } else if showIdleBottle {
                            bottleSplitPill(referenceDate: context.date)
                        } else if showIdlePump {
                            idlePumpPill(referenceDate: context.date, compact: false)
                        }
                    }
                }
            }
        }
    }

    private func diaperSegmentControl(referenceDate: Date) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Diaper")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary)

                Spacer(minLength: 4)

                if let lastDiaper {
                    Text(relativeAgoText(from: lastDiaper.startTime, to: referenceDate))
                        .font(.caption2)
                        .foregroundStyle(SlumberTheme.textSecondary.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            HStack(spacing: 0) {
                ForEach(Array(DiaperKind.allCases.enumerated()), id: \.element.id) { index, kind in
                    let isFlashed = flashedDiaperKind == kind
                    Button {
                        handleDiaperTap(kind)
                    } label: {
                        HStack(spacing: 5) {
                            if isFlashed {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(QuickTrackerPalette.success)
                            } else {
                                DiaperIconView(kind: kind, size: 12)
                                Text(kind.label)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(SlumberTheme.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(isFlashed ? QuickTrackerPalette.success.opacity(0.22) : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < DiaperKind.allCases.count - 1 {
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 1, height: 22)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SlumberTheme.elevatedControl)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .sensoryFeedback(.impact(weight: .light), trigger: diaperHapticTrigger)
        }
    }

    private func handleDiaperTap(_ kind: DiaperKind) {
        diaperHapticTrigger += 1
        onLogDiaper(kind)
        withAnimation(.easeInOut(duration: 0.14)) {
            flashedDiaperKind = kind
        }
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            await MainActor.run {
                if flashedDiaperKind == kind {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        flashedDiaperKind = nil
                    }
                }
            }
        }
    }

    private func nursingSegmentControl(referenceDate: Date) -> some View {
        let lastSide = lastNursing?.nursingSide

        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                HStack(spacing: 4) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(QuickTrackerPalette.nursing)
                    Text("Nursing")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textSecondary)
                }

                Spacer(minLength: 4)

                if let lastNursing {
                    let ago = relativeAgoText(from: lastNursing.startTime, to: referenceDate)
                    let lastText = lastSide.map { String(localized: "\(ago) · Last \($0.shortLabel)") } ?? ago
                    Text(lastText)
                        .font(.caption2)
                        .foregroundStyle(SlumberTheme.textSecondary.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            HStack(spacing: 0) {
                ForEach(Array(NursingSide.allCases.enumerated()), id: \.element.id) { index, side in
                    let isFlashed = flashedNursingSide == side
                    let isLastSide = lastSide == side
                    Button {
                        handleNursingTap(side)
                    } label: {
                        HStack(spacing: 5) {
                            if isFlashed {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(QuickTrackerPalette.success)
                            } else {
                                if isLastSide {
                                    Circle()
                                        .fill(QuickTrackerPalette.nursing)
                                        .frame(width: 5, height: 5)
                                }
                                Text(side.shortLabel)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isLastSide ? QuickTrackerPalette.nursing : SlumberTheme.textPrimary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(isFlashed ? QuickTrackerPalette.success.opacity(0.22) : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < NursingSide.allCases.count - 1 {
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 1, height: 22)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SlumberTheme.elevatedControl)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .sensoryFeedback(.impact(weight: .light), trigger: nursingHapticTrigger)
        }
    }

    private func handleNursingTap(_ side: NursingSide) {
        nursingHapticTrigger += 1
        onLogNursing(side)
        withAnimation(.easeInOut(duration: 0.14)) {
            flashedNursingSide = side
        }
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            await MainActor.run {
                if flashedNursingSide == side {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        flashedNursingSide = nil
                    }
                }
            }
        }
    }

    private func bottleSplitPill(referenceDate: Date) -> some View {
        let defaultAmount = BabyProfileStore.lastBottleMl

        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                HStack(spacing: 4) {
                    BabyBottleIconView(size: 10)
                    Text("Bottle")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textSecondary)
                }

                Spacer(minLength: 4)

                if let lastBottle {
                    Text(relativeAgoText(from: lastBottle.startTime, to: referenceDate))
                        .font(.caption2)
                        .foregroundStyle(SlumberTheme.textSecondary.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            HStack(spacing: 0) {
                Button {
                    handleQuickBottleTap()
                } label: {
                    HStack(spacing: 6) {
                        if flashedBottle {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(QuickTrackerPalette.success)
                        } else {
                            BabyBottleIconView(size: 12)
                            Text("Log \(volumeUnit.format(ml: defaultAmount))")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(SlumberTheme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background(flashedBottle ? QuickTrackerPalette.success.opacity(0.22) : Color.clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Rectangle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 1, height: 22)

                Button(action: onOpenBottleAdjust) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(QuickTrackerPalette.bottle)
                        .frame(width: 44, height: 38)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Adjust bottle amount")
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SlumberTheme.elevatedControl)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .sensoryFeedback(.impact(weight: .light), trigger: bottleHapticTrigger)
        }
    }

    private func handleQuickBottleTap() {
        bottleHapticTrigger += 1
        onQuickLogBottle()
        withAnimation(.easeInOut(duration: 0.14)) {
            flashedBottle = true
        }
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.18)) {
                    flashedBottle = false
                }
            }
        }
    }

    private func idlePumpPill(referenceDate: Date, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Pump")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary)

                Spacer(minLength: 4)

                if let lastPump = lastCompletedPump {
                    let ago = relativeAgoText(from: lastPump.endTime ?? lastPump.startTime, to: referenceDate)
                    let suffix: String = if !compact, let total = lastPump.pumpTotalMl {
                        "\(ago) · \(volumeUnit.format(ml: total))"
                    } else {
                        ago
                    }
                    Text(suffix)
                        .font(.caption2)
                        .foregroundStyle(SlumberTheme.textSecondary.opacity(0.85))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            Button(action: onTogglePump) {
                HStack(spacing: 6) {
                    Image(systemName: "waterbottle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(QuickTrackerPalette.pump)

                    Text(compact ? "Pump" : "Start Pump")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(SlumberTheme.elevatedControl)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.09), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .light), trigger: activePump?.id)
        }
    }

    private func activePumpBar(_ pump: TrackingEvent) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            HStack(spacing: 10) {
                Image(systemName: "waterbottle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(QuickTrackerPalette.pump)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Pumping")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(QuickTrackerPalette.pump)

                    Text(SleepFormatting.formatLiveTimer(duration: pump.duration(at: context.date)))
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(SlumberTheme.textPrimary)
                }

                Spacer()

                Button(action: onTogglePump) {
                    Text("Stop")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: 0x19080E))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule(style: .continuous)
                                .fill(QuickTrackerPalette.pump)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(QuickTrackerPalette.pump.opacity(0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(QuickTrackerPalette.pump.opacity(0.36), lineWidth: 1)
            )
        }
    }

    private func relativeAgoText(from date: Date, to now: Date) -> String {
        let elapsed = max(0, now.timeIntervalSince(date))
        if elapsed < 60 {
            return String(localized: "Just now")
        }
        return String(localized: "\(SleepFormatting.formatDuration(elapsed)) ago")
    }
}

// MARK: - Prediction Copy Helpers

private enum SleepPredictionCopy {
    static func title(for prediction: SleepPrediction) -> String {
        switch prediction.state {
        case let .nextSleep(_, _, _, _, isBedtime):
            return isBedtime ? String(localized: "Estimated Bedtime") : String(localized: "Next Nap")
        case .expectedWake:
            return String(localized: "Expected Wake")
        case .stale:
            return String(localized: "Sleep Predictions")
        }
    }

    static func windowRange(start: Date, end: Date) -> String {
        "\(start.formatted(date: .omitted, time: .shortened))–\(end.formatted(date: .omitted, time: .shortened))"
    }

    static func relativeCountdown(to target: Date, windowStart: Date, windowEnd: Date, at now: Date) -> String {
        if now >= windowStart && now <= windowEnd {
            return String(localized: "Sweet spot")
        }
        let delta = target.timeIntervalSince(now)
        if delta > 0 {
            return String(localized: "in \(SleepFormatting.formatDuration(delta))")
        } else {
            return String(localized: "\(SleepFormatting.formatDuration(-delta)) past")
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
        case .stale:
            return String(localized: "Log a sleep to resume predictions")
        }
    }
}

// MARK: - History Row

private struct EventHistoryRow: View {
    let event: TrackingEvent
    let babyIndex: Int?
    let showBabyTag: Bool
    let volumeUnit: VolumeUnit

    private var accent: BabyColor {
        event.baby?.accentColor ?? .amber
    }

    var body: some View {
        if event.isDetachedOrDeleted {
            EmptyView()
        } else {
            rowContent
        }
    }

    private var rowContent: some View {
        HStack(spacing: 14) {
            leadingBadge

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(primaryTitle)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)
                        .lineLimit(1)

                    if event.isActive {
                        let badgeColor = event.type == .pump ? QuickTrackerPalette.pump : accent.color
                        Text("LIVE")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(badgeColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                Capsule()
                                    .fill(badgeColor.opacity(0.16))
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

                    Text(subtitleText)
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                Text(trailingText)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(trailingColor)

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
                    event.isActive
                        ? (event.type == .pump ? QuickTrackerPalette.pump.opacity(0.35) : accent.border)
                        : SlumberTheme.cardBorder,
                    lineWidth: 1
                )
        )
    }

    @ViewBuilder
    private var leadingBadge: some View {
        switch event.type {
        case .sleep:
            ZStack {
                Circle()
                    .fill(accent.tint)
                    .frame(width: 42, height: 42)
                Image(systemName: event.isActive ? "moon.zzz.fill" : "moon.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent.color)
            }

        case .diaper:
            DiaperHistoryBadge(kind: event.diaperKind ?? .wet)
                .frame(width: 42, height: 42)

        case .nursing:
            ZStack {
                Circle()
                    .fill(QuickTrackerPalette.nursing.opacity(0.15))
                    .frame(width: 42, height: 42)
                Image(systemName: "heart.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(QuickTrackerPalette.nursing)
            }

        case .bottle:
            ZStack {
                Circle()
                    .fill(QuickTrackerPalette.bottle.opacity(0.15))
                    .frame(width: 42, height: 42)
                BabyBottleIconView(size: 16)
            }

        case .pump:
            ZStack {
                Circle()
                    .fill(QuickTrackerPalette.pump.opacity(0.15))
                    .frame(width: 42, height: 42)
                Image(systemName: "waterbottle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(QuickTrackerPalette.pump)
            }
        }
    }

    private var primaryTitle: String {
        switch event.type {
        case .sleep:
            let start = event.startTime.formatted(date: .omitted, time: .shortened)
            if let endTime = event.endTime {
                let end = endTime.formatted(date: .omitted, time: .shortened)
                return "\(start) – \(end)"
            }
            return String(localized: "\(start) – Ongoing")

        case .diaper:
            return (event.diaperKind ?? .wet).historyTitle

        case .nursing:
            return (event.nursingSide ?? .left).historyTitle

        case .bottle:
            if let ml = event.bottleMl {
                return String(localized: "Bottle · \(volumeUnit.format(ml: ml))")
            }
            return String(localized: "Bottle")

        case .pump:
            if event.isActive {
                return String(localized: "Pumping")
            }
            if let total = event.pumpTotalMl, total > 0 {
                return String(localized: "Pumped \(volumeUnit.format(ml: total))")
            }
            return String(localized: "Pumping Session")
        }
    }

    private var subtitleText: String {
        let day = SleepFormatting.relativeDayLabel(for: event.startTime)
        let time = event.startTime.formatted(date: .omitted, time: .shortened)

        switch event.type {
        case .sleep:
            let pausedDuration = event.effectivePausedDuration
            if pausedDuration >= 60 {
                return String(localized: "\(day) · \(SleepFormatting.formatDuration(pausedDuration)) awake")
            }
            return day

        case .diaper, .nursing, .bottle:
            return "\(day) · \(time)"

        case .pump:
            if let left = event.pumpLeftMl, let right = event.pumpRightMl, left + right > 0 {
                return String(localized: "\(day) · \(time) · L \(volumeUnit.formatValue(ml: left)) · R \(volumeUnit.formatValue(ml: right))")
            }
            return "\(day) · \(time)"
        }
    }

    private var trailingText: String {
        switch event.type {
        case .sleep:
            return SleepFormatting.formatDuration(event.duration())
        case .diaper:
            return (event.diaperKind ?? .wet).label
        case .nursing:
            return (event.nursingSide ?? .left).shortLabel
        case .bottle:
            return event.bottleMl.map { volumeUnit.format(ml: $0) } ?? ""
        case .pump:
            return SleepFormatting.formatDuration(event.duration())
        }
    }

    private var trailingColor: Color {
        if event.isActive {
            return event.type == .pump ? QuickTrackerPalette.pump : accent.color
        }
        return (event.type == .diaper || event.type == .nursing) ? SlumberTheme.textSecondary : SlumberTheme.textPrimary
    }
}

private struct SlumberSkeletonModifier: ViewModifier {
    let active: Bool
    @State private var isPulsing = false

    func body(content: Content) -> some View {
        content
            .redacted(reason: active ? .placeholder : [])
            .opacity(active ? (isPulsing ? 0.55 : 0.9) : 1)
            .allowsHitTesting(!active)
            .onAppear {
                updateAnimation(for: active)
            }
            .onChange(of: active) { _, newValue in
                updateAnimation(for: newValue)
            }
    }

    private func updateAnimation(for active: Bool) {
        if active {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                isPulsing = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) {
                isPulsing = false
            }
        }
    }
}

private extension View {
    func slumberListRow(insets: EdgeInsets) -> some View {
        self
            .listRowInsets(insets)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    func slumberSkeleton(_ active: Bool) -> some View {
        modifier(SlumberSkeletonModifier(active: active))
    }
}

#Preview {
    ContentView()
        .modelContainer(SharedModelContainer.shared.container)
        .preferredColorScheme(.dark)
}
