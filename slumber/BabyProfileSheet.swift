import SwiftData
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

/// Sheet for editing baby profiles (name, accent color, birth date) and adding additional babies.
struct BabyProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @Query(sort: [
        SortDescriptor(\Baby.sortOrder, order: .forward),
        SortDescriptor(\Baby.createdAt, order: .forward)
    ])
    private var fetchedBabies: [Baby]

    @State private var babyOrder: [UUID] = BabyProfileStore.babyDisplayOrder

    private var babies: [Baby] {
        BabyProfileStore.ordered(fetchedBabies, using: babyOrder)
    }

    let initialBabyID: UUID?

    @State private var selectedBabyID: UUID?
    @State private var isAddingNew = false

    @State private var nameInput = ""
    @State private var selectedColor: BabyColor = .amber
    @State private var hasBirthDate = false
    @State private var selectedBirthDate: Date = Calendar.current.date(byAdding: .month, value: -3, to: .now) ?? .now
    @State private var trackDiapers = false
    @State private var trackPumping = false
    @State private var trackNursing = false
    @State private var trackBottle = false
    @State private var volumeUnit: VolumeUnit = BabyProfileStore.volumeUnit
    @State private var notifySleepWindow = false
    @State private var notifySleepWindowSound = false
    @State private var notificationAuthStatus: UNAuthorizationStatus = .notDetermined

    @State private var showDeleteConfirmation = false
    @State private var showReorderSheet = false
    @State private var errorMessage: String?
    @State private var isPreparingShare = false
    @State private var activeShareSession: ActiveCloudShareSession?

    init(initialBabyID: UUID? = nil) {
        self.initialBabyID = initialBabyID
    }

    private var selectedBaby: Baby? {
        guard !isAddingNew else { return nil }
        if let selectedBabyID, let match = babies.first(where: { $0.id == selectedBabyID }) {
            return match
        }
        return babies.first
    }

    private var ageMonths: Double {
        BabyProfileStore.ageInMonths(from: selectedBirthDate)
    }

    private var ageBaseline: SleepPredictionEngine.AgeBaseline {
        SleepPredictionEngine.AgeBaseline.forAge(months: ageMonths)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if babies.count > 1 || isAddingNew {
                        babySelectorStrip
                    }

                    previewBanner
                    nameAndColorCard
                    birthDateCard
                    sleepNotificationsCard
                    quickTrackersCard

                    if !isAddingNew, let baby = selectedBaby {
                        sharingCard(for: baby)
                    }

                    if !isAddingNew {
                        addAnotherBabyButton
                    }

                    if !isAddingNew, let baby = selectedBaby, babies.count > 1 || !baby.isOwnedByCurrentUser {
                        deleteBabyButton
                    }

                    if !isAddingNew {
                        appVersionFooter
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(SlumberTheme.background.ignoresSafeArea())
            .navigationTitle(isAddingNew ? "Add Baby" : (babies.count > 1 ? "Babies" : "Baby Profile"))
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
                    Button(isAddingNew ? "Add" : "Save") {
                        saveChanges()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(selectedColor.color)
                }
            }
            .confirmationDialog(
                selectedBaby?.isOwnedByCurrentUser == false
                    ? "Leave \(selectedBaby?.displayName() ?? String(localized: "Baby"))?"
                    : "Remove \(selectedBaby?.displayName() ?? String(localized: "Baby"))?",
                isPresented: $showDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button(
                    selectedBaby?.isOwnedByCurrentUser == false
                        ? "Leave Shared Baby"
                        : "Remove Baby & Sleep History",
                    role: .destructive
                ) {
                    Task {
                        await deleteSelectedBaby()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                if selectedBaby?.isOwnedByCurrentUser == false {
                    Text("This leaves the iCloud share and removes this baby from your device without deleting the owner's sleep history. You'll need a new invite from the owner to rejoin.")
                } else {
                    Text("This permanently removes this baby profile and all of their logged sleep sessions.")
                }
            }
            .sheet(item: $activeShareSession) { session in
                CloudSharingSheet(
                    share: session.share,
                    container: session.container,
                    babyTitle: session.baby.displayName(),
                    onDidSave: {
                        CloudKitSyncManager.shared.handleShareSaved(for: session.baby)
                    },
                    onDidStop: {
                        CloudKitSyncManager.shared.handleShareStopped(for: session.baby)
                        activeShareSession = nil
                    },
                    onError: { error in
                        errorMessage = error.localizedDescription
                    }
                )
            }
            .sheet(isPresented: $showReorderSheet) {
                ReorderBabiesSheet(babies: babies) { newOrder in
                    BabyProfileStore.babyDisplayOrder = newOrder
                    babyOrder = newOrder
                    NotificationCenter.default.post(name: .slumberBabyOrderDidChange, object: nil)
                    WidgetCenter.shared.reloadAllTimelines()
                    ControlCenter.shared.reloadAllControls()
                }
                .preferredColorScheme(.dark)
            }
            .alert("Unable to Save", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear {
                _ = try? TrackingManager.shared.fetchBabies()
                let initial = babies.first(where: { $0.id == initialBabyID }) ?? babies.first
                if let initial {
                    selectBaby(initial)
                }
            }
            .task {
                notificationAuthStatus = await SleepNotificationManager.shared.authorizationStatus()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    Task {
                        notificationAuthStatus = await SleepNotificationManager.shared.authorizationStatus()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Baby Selector Strip (2+ babies or adding)

    private var babySelectorStrip: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(babies.enumerated()), id: \.element.id) { index, baby in
                        let isSelected = !isAddingNew && selectedBaby?.id == baby.id
                        Button {
                            selectBaby(baby)
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(baby.accentColor.color)
                                    .frame(width: 8, height: 8)

                                Text(baby.displayName(fallbackIndex: index))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(isSelected ? SlumberTheme.background : SlumberTheme.textPrimary)

                                if baby.isShared {
                                    Image(systemName: "person.2.fill")
                                        .font(.caption2)
                                        .foregroundStyle(isSelected ? SlumberTheme.background.opacity(0.85) : SlumberTheme.textSecondary)
                                }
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

                    Button {
                        startAddingNewBaby()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "plus")
                                .font(.caption.weight(.bold))
                            Text("Add")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(isAddingNew ? SlumberTheme.background : SlumberTheme.amber)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isAddingNew ? SlumberTheme.amber : SlumberTheme.amberTint)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if babies.count > 1 {
                Button {
                    showReorderSheet = true
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(
                            Circle()
                                .fill(SlumberTheme.cardBackground)
                        )
                        .overlay(
                            Circle()
                                .strokeBorder(SlumberTheme.cardBorder, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reorder Babies")
            }
        }
    }

    // MARK: - Preview Banner

    private var previewBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(selectedColor.tint)
                        .frame(width: 40, height: 40)

                    Image(systemName: "figure.child")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(selectedColor.color)
                }

                VStack(alignment: .leading, spacing: 2) {
                    let trimmed = nameInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    Text(trimmed.isEmpty ? (isAddingNew ? String(localized: "New Baby") : String(localized: "Baby")) : trimmed)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(SlumberTheme.textPrimary)

                    if hasBirthDate {
                        Text(BabyProfileStore.ageDisplayString(from: selectedBirthDate))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(selectedColor.color)
                    } else {
                        Text("Age not set")
                            .font(.subheadline)
                            .foregroundStyle(SlumberTheme.textSecondary)
                    }
                }

                Spacer()
            }

            if hasBirthDate {
                Text("Typical baseline for this age: \(SleepFormatting.formatDuration(ageBaseline.wakeWindow)) wake windows and ~\(SleepFormatting.formatDuration(ageBaseline.napDuration)) naps. Predictions blend with logged sleeps.")
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Name and birth date are optional. Adding a birth date unlocks age-aware sleep predictions right away.")
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(SlumberTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(selectedColor.border, lineWidth: 1)
        )
    }

    // MARK: - Name & Color Card

    private var nameAndColorCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Name")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary)

                TextField("Optional (e.g. Maya)", text: $nameInput)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .font(.body.weight(.medium))
                    .foregroundStyle(SlumberTheme.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(SlumberTheme.elevatedControl)
                    )
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Color")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textSecondary)

                    Spacer()

                    Text(selectedColor.displayName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(selectedColor.color)
                }

                HStack(spacing: 12) {
                    ForEach(BabyColor.allCases) { option in
                        let isSelected = selectedColor == option
                        Button {
                            selectedColor = option
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(option.color)
                                    .frame(width: 34, height: 34)

                                if isSelected {
                                    Circle()
                                        .strokeBorder(SlumberTheme.background, lineWidth: 2.5)
                                        .frame(width: 28, height: 28)

                                    Image(systemName: "checkmark")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(SlumberTheme.background)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(option.displayName)
                    }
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

    // MARK: - Birth Date Card

    private var birthDateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $hasBirthDate.animation(.snappy)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Birth Date")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)
                    Text("Used for age-aware nap & bedtime predictions")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }
            }
            .tint(selectedColor.color)

            if hasBirthDate {
                DatePicker(
                    "Birth Date",
                    selection: $selectedBirthDate,
                    in: ...Date.now,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(selectedColor.color)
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

    // MARK: - iCloud Sharing Card

    private func sharingCard(for baby: Baby) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(selectedColor.tint)
                        .frame(width: 36, height: 36)

                    Image(systemName: baby.isShared ? "person.2.fill" : "person.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selectedColor.color)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        !baby.isOwnedByCurrentUser
                            ? "Shared with You"
                            : (baby.isSharedWithOthers ? "Shared via iCloud" : "Share with Caregivers")
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textPrimary)

                    Text(
                        !baby.isOwnedByCurrentUser
                            ? "Sleep logs stay in sync with everyone on this share."
                            : "Invite a partner or caregiver over iCloud so sleep logs sync automatically."
                    )
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            Button {
                Task {
                    await startSharing(baby: baby)
                }
            } label: {
                HStack(spacing: 8) {
                    if isPreparingShare {
                        ProgressView()
                            .tint(selectedColor.color)
                            .scaleEffect(0.85)
                    } else {
                        Image(systemName: baby.isShared ? "person.2" : "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                    }
                    Text(
                        isPreparingShare
                            ? "Preparing iCloud Share..."
                            : (baby.isShared ? "Manage Sharing" : "Share Baby")
                    )
                    .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(selectedColor.color)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(selectedColor.tint)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(selectedColor.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(isPreparingShare)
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

    // MARK: - Quick Trackers Card

    private var quickTrackersCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Quick Trackers")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.textSecondary)

                Text("Optional 1-tap controls shown under this baby's sleep card.")
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary.opacity(0.85))
            }

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 34, height: 34)
                    DiaperIconView(kind: .both, size: 13)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Diapers")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)
                    Text("1-tap Wet, Dirty, or Both pill")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }

                Spacer()

                Toggle("", isOn: $trackDiapers)
                    .labelsHidden()
                    .tint(QuickTrackerPalette.wet)
            }

            Rectangle()
                .fill(SlumberTheme.cardBorder)
                .frame(height: 1)

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(QuickTrackerPalette.nursing.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: "heart.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(QuickTrackerPalette.nursing)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Nursing")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)
                    Text("1-tap L, R, or Both instant log")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }

                Spacer()

                Toggle("", isOn: $trackNursing)
                    .labelsHidden()
                    .tint(QuickTrackerPalette.nursing)
            }

            Rectangle()
                .fill(SlumberTheme.cardBorder)
                .frame(height: 1)

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(QuickTrackerPalette.bottle.opacity(0.16))
                        .frame(width: 34, height: 34)
                    BabyBottleIconView(size: 15)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Bottle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)
                    Text("1-tap usual amount & draggable adjuster")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }

                Spacer()

                Toggle("", isOn: $trackBottle)
                    .labelsHidden()
                    .tint(QuickTrackerPalette.bottle)
            }

            Rectangle()
                .fill(SlumberTheme.cardBorder)
                .frame(height: 1)

            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(QuickTrackerPalette.pump.opacity(0.16))
                        .frame(width: 34, height: 34)
                    Image(systemName: "waterbottle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(QuickTrackerPalette.pump)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Pumping")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)
                    Text("Timer & draggable L/R bottle output")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }

                Spacer()

                Toggle("", isOn: $trackPumping)
                    .labelsHidden()
                    .tint(QuickTrackerPalette.pump)
            }

            if trackPumping || trackBottle {
                Rectangle()
                    .fill(SlumberTheme.cardBorder)
                    .frame(height: 1)

                HStack {
                    Text("Volume Units")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(SlumberTheme.textSecondary)

                    Spacer()

                    HStack(spacing: 4) {
                        ForEach(VolumeUnit.allCases) { unit in
                            let isSelected = volumeUnit == unit
                            Button {
                                volumeUnit = unit
                            } label: {
                                Text(unit.label)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(isSelected ? SlumberTheme.background : SlumberTheme.textSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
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

    // MARK: - Sleep Window Notifications Card

    private var sleepNotificationsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(selectedColor.tint)
                        .frame(width: 34, height: 34)
                    Image(systemName: notifySleepWindow ? "bell.fill" : "bell")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selectedColor.color)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Sleep Window Alert")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SlumberTheme.textPrimary)
                    Text("Quiet heads-up on this device when a nap or bedtime window opens")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)
                }

                Spacer()

                Toggle(
                    "",
                    isOn: Binding(
                        get: { notifySleepWindow },
                        set: { newValue in
                            handleSleepAlertToggle(newValue)
                        }
                    )
                )
                .labelsHidden()
                .tint(selectedColor.color)
            }

            if notifySleepWindow {
                Rectangle()
                    .fill(SlumberTheme.cardBorder)
                    .frame(height: 1)

                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(SlumberTheme.elevatedControl)
                            .frame(width: 34, height: 34)
                        Image(systemName: notifySleepWindowSound ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(notifySleepWindowSound ? selectedColor.color : SlumberTheme.textSecondary)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Play Sound")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SlumberTheme.textPrimary)
                        Text("Off by default for a silent banner")
                            .font(.caption)
                            .foregroundStyle(SlumberTheme.textSecondary)
                    }

                    Spacer()

                    Toggle("", isOn: $notifySleepWindowSound)
                        .labelsHidden()
                        .tint(selectedColor.color)
                }
            }

            if notificationAuthStatus == .denied {
                Rectangle()
                    .fill(SlumberTheme.cardBorder)
                    .frame(height: 1)

                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(SlumberTheme.amber)

                    Text("Notifications are disabled in iOS Settings.")
                        .font(.caption)
                        .foregroundStyle(SlumberTheme.textSecondary)

                    Spacer(minLength: 6)

                    Button("Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SlumberTheme.background)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(selectedColor.color)
                    )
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

    private func handleSleepAlertToggle(_ isOn: Bool) {
        guard isOn else {
            notifySleepWindow = false
            return
        }

        Task {
            let status = await SleepNotificationManager.shared.authorizationStatus()
            notificationAuthStatus = status

            switch status {
            case .authorized, .provisional, .ephemeral:
                notifySleepWindow = true
            case .notDetermined:
                let granted = await SleepNotificationManager.shared.requestAuthorization()
                notificationAuthStatus = await SleepNotificationManager.shared.authorizationStatus()
                notifySleepWindow = granted
            case .denied:
                notifySleepWindow = false
            @unknown default:
                notifySleepWindow = false
            }
        }
    }

    // MARK: - Actions

    private var addAnotherBabyButton: some View {
        Button {
            startAddingNewBaby()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                Text("Add Another Baby")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(SlumberTheme.amber)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(SlumberTheme.amberTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(SlumberTheme.amberBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var deleteBabyButton: some View {
        Button {
            showDeleteConfirmation = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selectedBaby?.isOwnedByCurrentUser == false ? "rectangle.portrait.and.arrow.right" : "trash")
                    .font(.subheadline.weight(.semibold))
                Text(selectedBaby?.isOwnedByCurrentUser == false ? "Leave Shared Baby" : "Remove Baby")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(SlumberTheme.destructive)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(SlumberTheme.destructiveTint)
            )
        }
        .buttonStyle(.plain)
    }

    private var appVersionText: String? {
        let info = Bundle.main.infoDictionary
        guard let version = info?["CFBundleShortVersionString"] as? String, !version.isEmpty else {
            return nil
        }
        if let build = info?["CFBundleVersion"] as? String, !build.isEmpty {
            return String(localized: "Version \(version) (\(build))")
        }
        return String(localized: "Version \(version)")
    }

    @ViewBuilder
    private var appVersionFooter: some View {
        if let versionText = appVersionText {
            Text(versionText)
                .font(.caption)
                .foregroundStyle(SlumberTheme.textSecondary.opacity(0.7))
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
        }
    }

    // MARK: - State Helpers

    private func selectBaby(_ baby: Baby) {
        isAddingNew = false
        selectedBabyID = baby.id
        nameInput = baby.name
        selectedColor = baby.accentColor
        trackDiapers = baby.trackDiapers
        trackPumping = baby.trackPumping
        trackNursing = baby.trackNursing
        trackBottle = baby.trackBottle
        volumeUnit = BabyProfileStore.volumeUnit
        notifySleepWindow = SleepNotificationManager.shared.isEnabled(for: baby.id)
        notifySleepWindowSound = SleepNotificationManager.shared.playsSound(for: baby.id)
        if let birthDate = baby.birthDate {
            hasBirthDate = true
            selectedBirthDate = birthDate
        } else {
            hasBirthDate = false
            selectedBirthDate = Calendar.current.date(byAdding: .month, value: -3, to: .now) ?? .now
        }
    }

    private func startAddingNewBaby() {
        isAddingNew = true
        selectedBabyID = nil
        nameInput = ""
        selectedColor = BabyColor.suggested(forIndex: babies.count)
        trackDiapers = false
        trackPumping = false
        trackNursing = false
        trackBottle = false
        notifySleepWindow = false
        notifySleepWindowSound = false
        hasBirthDate = false
        selectedBirthDate = Calendar.current.date(byAdding: .month, value: -3, to: .now) ?? .now
    }

    private func saveChanges() {
        let birthDateToSave: Date? = hasBirthDate ? selectedBirthDate : nil
        do {
            BabyProfileStore.volumeUnit = volumeUnit
            if isAddingNew {
                let newBaby = try TrackingManager.shared.addBaby(
                    name: nameInput,
                    birthDate: birthDateToSave,
                    color: selectedColor,
                    trackDiapers: trackDiapers,
                    trackPumping: trackPumping,
                    trackNursing: trackNursing,
                    trackBottle: trackBottle
                )
                SleepNotificationManager.shared.setEnabled(notifySleepWindow, for: newBaby.id)
                SleepNotificationManager.shared.setPlaysSound(notifySleepWindowSound, for: newBaby.id)
                let newBabyID = newBaby.id
                Task {
                    await SleepNotificationManager.shared.reschedule(forBabyID: newBabyID)
                }
            } else if let baby = selectedBaby {
                try TrackingManager.shared.updateBaby(
                    baby,
                    name: nameInput,
                    birthDate: birthDateToSave,
                    color: selectedColor,
                    trackDiapers: trackDiapers,
                    trackPumping: trackPumping,
                    trackNursing: trackNursing,
                    trackBottle: trackBottle
                )
                SleepNotificationManager.shared.setEnabled(notifySleepWindow, for: baby.id)
                SleepNotificationManager.shared.setPlaysSound(notifySleepWindowSound, for: baby.id)
                let updatedBabyID = baby.id
                Task {
                    await SleepNotificationManager.shared.reschedule(forBabyID: updatedBabyID)
                }
                if baby.id == babies.first?.id {
                    BabyProfileStore.birthDate = birthDateToSave
                }
            }
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startSharing(baby: Baby) async {
        isPreparingShare = true
        defer { isPreparingShare = false }

        do {
            // Persist any unsaved name/color/birthDate edits before generating the share.
            let birthDateToSave: Date? = hasBirthDate ? selectedBirthDate : nil
            BabyProfileStore.volumeUnit = volumeUnit
            try TrackingManager.shared.updateBaby(
                baby,
                name: nameInput,
                birthDate: birthDateToSave,
                color: selectedColor,
                trackDiapers: trackDiapers,
                trackPumping: trackPumping,
                trackNursing: trackNursing,
                trackBottle: trackBottle
            )
            SleepNotificationManager.shared.setEnabled(notifySleepWindow, for: baby.id)
            SleepNotificationManager.shared.setPlaysSound(notifySleepWindowSound, for: baby.id)
            let updatedBabyID = baby.id
            Task {
                await SleepNotificationManager.shared.reschedule(forBabyID: updatedBabyID)
            }
            let (share, container) = try await CloudKitSyncManager.shared.prepareShare(for: baby)
            activeShareSession = ActiveCloudShareSession(share: share, container: container, baby: baby)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteSelectedBaby() async {
        guard let baby = selectedBaby else { return }
        do {
            try await TrackingManager.shared.deleteBaby(baby)
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    BabyProfileSheet()
        .modelContainer(SharedModelContainer.shared.container)
}

/// Compact sheet allowing each caregiver to set a per-device display order for babies.
private struct ReorderBabiesSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var orderedBabies: [Baby]
    let onSave: ([UUID]) -> Void

    init(babies: [Baby], onSave: @escaping ([UUID]) -> Void) {
        _orderedBabies = State(initialValue: babies)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text("Only affects this device. Shared caregivers keep their own order.")
                    .font(.caption)
                    .foregroundStyle(SlumberTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 8)

                List {
                    ForEach(Array(orderedBabies.enumerated()), id: \.element.id) { index, baby in
                        HStack(spacing: 12) {
                            Circle()
                                .fill(baby.accentColor.color)
                                .frame(width: 10, height: 10)

                            Text(baby.displayName(fallbackIndex: index))
                                .font(.body.weight(.semibold))
                                .foregroundStyle(SlumberTheme.textPrimary)

                            if baby.isShared {
                                Image(systemName: "person.2.fill")
                                    .font(.caption)
                                    .foregroundStyle(SlumberTheme.textSecondary)
                            }

                            Spacer()
                        }
                        .padding(.vertical, 4)
                        .listRowBackground(SlumberTheme.cardBackground)
                        .listRowSeparatorTint(SlumberTheme.cardBorder)
                    }
                    .onMove { source, destination in
                        orderedBabies.move(fromOffsets: source, toOffset: destination)
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .environment(\.editMode, .constant(.active))
            }
            .background(SlumberTheme.background.ignoresSafeArea())
            .navigationTitle("Reorder Babies")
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
                    Button("Done") {
                        onSave(orderedBabies.map(\.id))
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(SlumberTheme.amber)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}
