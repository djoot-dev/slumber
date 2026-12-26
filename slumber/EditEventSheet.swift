import SwiftData
import SwiftUI
import WidgetKit

/// Sheet for retroactively adjusting a sleep session's start/end times or deleting it.
struct EditEventSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Query(sort: [
        SortDescriptor(\Baby.sortOrder, order: .forward),
        SortDescriptor(\Baby.createdAt, order: .forward)
    ])
    private var fetchedBabies: [Baby]

    private var babies: [Baby] {
        BabyProfileStore.ordered(fetchedBabies)
    }

    let event: TrackingEvent

    @State private var selectedBabyID: UUID?
    @State private var startTime: Date
    @State private var endTime: Date?
    @State private var diaperKind: DiaperKind
    @State private var nursingSide: NursingSide
    @State private var bottleMl: Int
    @State private var pumpLeftMl: Int
    @State private var pumpRightMl: Int
    @State private var pauseIntervals: [TrackingEvent.PauseInterval]
    @State private var volumeUnit: VolumeUnit = BabyProfileStore.volumeUnit
    @State private var isProcessing = false
    @State private var showDeleteConfirmation = false
    @State private var errorMessage: String?

    private static let quickAdjustMinutes = [-15, -5, 5, 15]

    init(event: TrackingEvent) {
        self.event = event
        _selectedBabyID = State(initialValue: event.baby?.id)
        _startTime = State(initialValue: event.startTime)
        _endTime = State(initialValue: event.endTime)
        _diaperKind = State(initialValue: event.diaperKind ?? .wet)
        _nursingSide = State(initialValue: event.nursingSide ?? .left)
        _bottleMl = State(initialValue: event.bottleMl ?? BabyProfileStore.lastBottleMl)
        _pumpLeftMl = State(initialValue: event.pumpLeftMl ?? 0)
        _pumpRightMl = State(initialValue: event.pumpRightMl ?? 0)
        _pauseIntervals = State(initialValue: event.pauseIntervals)
    }

    private var isInstantEvent: Bool {
        event.type == .diaper || event.type == .nursing || event.type == .bottle
    }

    private var accentColor: Color {
        switch event.type {
        case .sleep: SlumberTheme.amber
        case .diaper: QuickTrackerPalette.wet
        case .nursing: QuickTrackerPalette.nursing
        case .bottle: QuickTrackerPalette.bottle
        case .pump: QuickTrackerPalette.pump
        }
    }

    private var sheetTitle: String {
        switch event.type {
        case .sleep: String(localized: "Edit Sleep")
        case .diaper: String(localized: "Edit Diaper")
        case .nursing: String(localized: "Edit Nursing")
        case .bottle: String(localized: "Edit Bottle")
        case .pump: String(localized: "Edit Pump")
        }
    }

    private var deleteTitle: String {
        switch event.type {
        case .sleep: String(localized: "Delete Sleep Session")
        case .diaper: String(localized: "Delete Diaper Log")
        case .nursing: String(localized: "Delete Nursing Log")
        case .bottle: String(localized: "Delete Bottle Log")
        case .pump: String(localized: "Delete Pump Session")
        }
    }

    private var isValidRange: Bool {
        if isInstantEvent { return true }
        guard let endTime else { return true }
        return endTime >= startTime
    }

    private var draftPausedDuration: TimeInterval {
        if !pauseIntervals.isEmpty {
            return pauseIntervals.reduce(0) { $0 + $1.duration }
        }
        return event.pauseIntervals.isEmpty ? event.totalPausedDuration : 0
    }

    private var durationSummary: String {
        let effectiveEnd = endTime ?? event.pausedAt ?? Date()
        let rawInterval = effectiveEnd.timeIntervalSince(startTime)
        if rawInterval < 0 {
            return String(localized: "Invalid range")
        }
        let netInterval = max(0, rawInterval - draftPausedDuration)
        return SleepFormatting.formatDuration(netInterval)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if !isInstantEvent {
                        durationBanner
                    }
                    if babies.count > 1 {
                        babyPickerCard
                    }
                    if event.type == .diaper {
                        diaperKindCard
                    }
                    if event.type == .nursing {
                        nursingSideCard
                    }
                    if event.type == .bottle {
                        bottleAmountCard
                    }
                    if event.type == .pump {
                        pumpOutputCard
                    }
                    startTimeCard
                    if !isInstantEvent {
                        endTimeCard
                    }
                    if event.type == .sleep && !pauseIntervals.isEmpty {
                        awakeGapsCard
                    }
                    deleteButton
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(SlumberTheme.background.ignoresSafeArea())
            .navigationTitle(sheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundStyle(SlumberTheme.textSecondary)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            await saveChanges()
                        }
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(isValidRange ? accentColor : SlumberTheme.textSecondary)
                    .disabled(!isValidRange || isProcessing)
                }
            }
            .confirmationDialog(
                "\(deleteTitle)?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button(deleteTitle, role: .destructive) {
                    Task {
                        await deleteSession()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This entry will be permanently removed.")
            }
            .alert("Unable to Save", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    // MARK: - Subviews

    private var babyPickerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Baby")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SlumberTheme.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(babies.enumerated()), id: \.element.id) { index, baby in
                        let isSelected = selectedBabyID == baby.id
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
                                    .fill(isSelected ? baby.accentColor.color : SlumberTheme.elevatedControl)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

    private var diaperKindCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Diaper Type")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SlumberTheme.textSecondary)

            HStack(spacing: 8) {
                ForEach(DiaperKind.allCases) { kind in
                    let isSelected = diaperKind == kind
                    Button {
                        diaperKind = kind
                    } label: {
                        HStack(spacing: 6) {
                            DiaperIconView(kind: kind, size: 13)
                            Text(kind.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(SlumberTheme.textPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSelected ? QuickTrackerPalette.wet.opacity(0.20) : SlumberTheme.elevatedControl)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(isSelected ? QuickTrackerPalette.wet.opacity(0.55) : Color.white.opacity(0.08), lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)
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

    private var nursingSideCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Side")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SlumberTheme.textSecondary)

            HStack(spacing: 8) {
                ForEach(NursingSide.allCases) { side in
                    let isSelected = nursingSide == side
                    Button {
                        nursingSide = side
                    } label: {
                        Text(side.displayLabel)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSelected ? QuickTrackerPalette.nursing : SlumberTheme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? QuickTrackerPalette.nursing.opacity(0.20) : SlumberTheme.elevatedControl)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(isSelected ? QuickTrackerPalette.nursing.opacity(0.55) : Color.white.opacity(0.08), lineWidth: 1.5)
                            )
                    }
                    .buttonStyle(.plain)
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

    private var bottleAmountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 6) {
                    BabyBottleIconView(size: 13)
                    Text("Amount")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(QuickTrackerPalette.bottle)
                }

                Spacer()

                Text(volumeUnit.format(ml: bottleMl))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(SlumberTheme.textPrimary)
            }

            BottleVolumeInputView(
                volumeMl: $bottleMl,
                unit: volumeUnit,
                headerTitle: nil
            )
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

    private var pumpOutputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Output", systemImage: "waterbottle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(QuickTrackerPalette.pump)

                Spacer()

                Text("Total \(volumeUnit.format(ml: pumpLeftMl + pumpRightMl))")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(SlumberTheme.textPrimary)
            }

            PumpBottleInputView(
                leftMl: $pumpLeftMl,
                rightMl: $pumpRightMl,
                unit: volumeUnit
            )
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

    private var awakeGapsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sun.horizon")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.amber)
                Text("Awake Gaps")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textPrimary)
                Spacer()
                Text(SleepFormatting.formatDuration(draftPausedDuration))
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(SlumberTheme.textSecondary)
            }

            ForEach(pauseIntervals) { gap in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(gap.start.formatted(date: .omitted, time: .shortened)) – \(gap.end.formatted(date: .omitted, time: .shortened))")
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(SlumberTheme.textPrimary)
                        Text(SleepFormatting.formatDuration(gap.duration))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(SlumberTheme.textSecondary)
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            pauseIntervals.removeAll { $0.id == gap.id }
                        }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.body)
                            .foregroundStyle(SlumberTheme.textSecondary.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove awake gap")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(SlumberTheme.elevatedControl)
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

    private var durationBanner: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(endTime == nil ? "Ongoing Duration" : "Total Duration")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary)

                Text(durationSummary)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isValidRange ? SlumberTheme.amber : SlumberTheme.destructive)
            }

            Spacer()

            if endTime == nil {
                Text("ACTIVE")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(SlumberTheme.amber)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(SlumberTheme.amberTint)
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

    private var startTimeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(
                    isInstantEvent ? "Time" : "Start Time",
                    systemImage: isInstantEvent ? "clock.fill" : (event.type == .pump ? "waterbottle.fill" : "moon.fill")
                )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accentColor)

                Spacer()

                Text(startTime.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(SlumberTheme.textPrimary)
            }

            quickAdjustRow { minutes in
                adjustStartTime(byMinutes: minutes)
            }

            DatePicker(
                isInstantEvent ? "Adjust Time" : "Adjust Start",
                selection: $startTime,
                displayedComponents: [.date, .hourAndMinute]
            )
            .datePickerStyle(.compact)
            .tint(accentColor)
            .foregroundStyle(SlumberTheme.textSecondary)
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

    private var endTimeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let currentEndTime = endTime {
                HStack {
                    Label("End Time", systemImage: "sunrise.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.amber)

                    Spacer()

                    Text(currentEndTime.formatted(date: .abbreviated, time: .shortened))
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(SlumberTheme.textPrimary)
                }

                quickAdjustRow { minutes in
                    adjustEndTime(byMinutes: minutes)
                }

                DatePicker(
                    "Adjust End",
                    selection: Binding(
                        get: { endTime ?? Date() },
                        set: { endTime = $0 }
                    ),
                    in: startTime...,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .datePickerStyle(.compact)
                .tint(SlumberTheme.amber)
                .foregroundStyle(SlumberTheme.textSecondary)
            } else {
                HStack {
                    Label("End Time", systemImage: "sunrise.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.amber)

                    Spacer()

                    Text("Currently sleeping")
                        .font(.subheadline)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }

                Button {
                    endTime = max(startTime, Date())
                } label: {
                    Text("End Session Now")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.amber)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(SlumberTheme.amberTint)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(SlumberTheme.amberBorder, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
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

    private func quickAdjustRow(onTap: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 8) {
            ForEach(Self.quickAdjustMinutes, id: \.self) { minutes in
                Button {
                    onTap(minutes)
                } label: {
                    Text(minutes > 0 ? "+\(minutes)m" : "\(minutes)m")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(SlumberTheme.amber)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(
                            Capsule()
                                .fill(SlumberTheme.elevatedControl)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(SlumberTheme.amberBorder, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: startTime)
                .sensoryFeedback(.selection, trigger: endTime)
            }
        }
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            showDeleteConfirmation = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "trash.fill")
                    .font(.subheadline.weight(.semibold))
                Text(deleteTitle)
                    .font(.body.weight(.semibold))
            }
            .foregroundStyle(SlumberTheme.destructive)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 54)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(SlumberTheme.destructiveTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(SlumberTheme.destructive.opacity(0.35), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isProcessing)
        .padding(.top, 6)
    }

    // MARK: - Actions

    private func adjustStartTime(byMinutes minutes: Int) {
        let candidate = startTime.addingTimeInterval(TimeInterval(minutes * 60))
        if !isInstantEvent, let endTime, candidate > endTime {
            startTime = endTime
        } else {
            startTime = candidate
        }
    }

    private func adjustEndTime(byMinutes minutes: Int) {
        guard let currentEnd = endTime else { return }
        let candidate = currentEnd.addingTimeInterval(TimeInterval(minutes * 60))
        endTime = max(startTime, candidate)
    }

    private func saveChanges() async {
        guard isValidRange, !isProcessing, !event.isDetachedOrDeleted else { return }
        isProcessing = true
        defer { isProcessing = false }

        do {
            if let selectedBabyID,
               let targetBaby = babies.first(where: { $0.id == selectedBabyID }),
               event.baby?.id != targetBaby.id {
                event.baby = targetBaby
            }

            var updatedMetadata = event.metadata
            let resolvedEndTime: Date?
            switch event.type {
            case .sleep:
                resolvedEndTime = endTime
                if pauseIntervals != event.pauseIntervals {
                    if pauseIntervals.isEmpty {
                        updatedMetadata.removeValue(forKey: TrackingEvent.MetadataKey.pauseIntervals)
                        event.totalPausedDuration = 0
                    } else if let data = try? JSONEncoder().encode(pauseIntervals.sorted { $0.start < $1.start }),
                              let json = String(data: data, encoding: .utf8) {
                        updatedMetadata[TrackingEvent.MetadataKey.pauseIntervals] = json
                        event.totalPausedDuration = pauseIntervals.reduce(0) { $0 + $1.duration }
                    }
                }
            case .diaper:
                updatedMetadata[TrackingEvent.MetadataKey.diaperKind] = diaperKind.rawValue
                resolvedEndTime = startTime
            case .nursing:
                updatedMetadata[TrackingEvent.MetadataKey.nursingSide] = nursingSide.rawValue
                resolvedEndTime = startTime
            case .bottle:
                updatedMetadata[TrackingEvent.MetadataKey.bottleMl] = String(bottleMl)
                BabyProfileStore.lastBottleMl = bottleMl
                resolvedEndTime = startTime
            case .pump:
                if pumpLeftMl > 0 || pumpRightMl > 0 {
                    updatedMetadata[TrackingEvent.MetadataKey.pumpLeftMl] = String(pumpLeftMl)
                    updatedMetadata[TrackingEvent.MetadataKey.pumpRightMl] = String(pumpRightMl)
                    BabyProfileStore.lastPumpLeftMl = pumpLeftMl
                    BabyProfileStore.lastPumpRightMl = pumpRightMl
                } else {
                    updatedMetadata.removeValue(forKey: TrackingEvent.MetadataKey.pumpLeftMl)
                    updatedMetadata.removeValue(forKey: TrackingEvent.MetadataKey.pumpRightMl)
                }
                resolvedEndTime = endTime
            }

            try await TrackingManager.shared.updateEvent(
                event,
                startTime: startTime,
                endTime: resolvedEndTime,
                metadata: updatedMetadata
            )
            if event.type == .sleep {
                WidgetCenter.shared.reloadAllTimelines()
                ControlCenter.shared.reloadAllControls()
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteSession() async {
        guard !isProcessing else { return }
        isProcessing = true
        defer { isProcessing = false }

        do {
            try await TrackingManager.shared.deleteEvent(event)
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    let container = SharedModelContainer.shared.container
    let sampleEvent = TrackingEvent(
        type: .sleep,
        startTime: .now.addingTimeInterval(-95 * 60),
        endTime: .now.addingTimeInterval(-15 * 60)
    )
    return EditEventSheet(event: sampleEvent)
        .modelContainer(container)
        .preferredColorScheme(.dark)
}
