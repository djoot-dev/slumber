import SwiftUI
import WidgetKit

/// Sheet for setting or updating the baby's birth date to enable age-aware sleep predictions.
struct BabyProfileSheet: View {
    @Environment(\.dismiss) private var dismiss

    @AppStorage(BabyProfileStore.birthDateKey, store: BabyProfileStore.userDefaults)
    private var birthDateTimestamp: Double = 0

    @State private var selectedDate: Date

    init() {
        let existing = BabyProfileStore.birthDate
        _selectedDate = State(initialValue: existing ?? Calendar.current.date(byAdding: .month, value: -3, to: .now) ?? .now)
    }

    private var hasSavedBirthDate: Bool {
        birthDateTimestamp > 0
    }

    private var ageMonths: Double {
        BabyProfileStore.ageInMonths(from: selectedDate)
    }

    private var ageBaseline: SleepPredictionEngine.AgeBaseline {
        SleepPredictionEngine.AgeBaseline.forAge(months: ageMonths)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ageSummaryBanner
                    birthDatePickerCard

                    if hasSavedBirthDate {
                        clearBirthDateButton
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(SlumberTheme.background.ignoresSafeArea())
            .navigationTitle("Baby Profile")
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
                        birthDateTimestamp = selectedDate.timeIntervalSince1970
                        WidgetCenter.shared.reloadAllTimelines()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(SlumberTheme.amber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var ageSummaryBanner: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "figure.child")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SlumberTheme.amber)

                Text(BabyProfileStore.ageDisplayString(from: selectedDate))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(SlumberTheme.textPrimary)

                Spacer()
            }

            Text("Typical baseline for this age: \(SleepFormatting.formatDuration(ageBaseline.wakeWindow)) wake windows and ~\(SleepFormatting.formatDuration(ageBaseline.napDuration)) naps. Predictions automatically blend with your logged sleeps.")
                .font(.caption)
                .foregroundStyle(SlumberTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(SlumberTheme.cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(SlumberTheme.amberBorder, lineWidth: 1)
        )
    }

    private var birthDatePickerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Birth Date")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SlumberTheme.textSecondary)

            DatePicker(
                "Birth Date",
                selection: $selectedDate,
                in: ...Date.now,
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            .tint(SlumberTheme.amber)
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

    private var clearBirthDateButton: some View {
        Button(role: .destructive) {
            birthDateTimestamp = 0
            WidgetCenter.shared.reloadAllTimelines()
            dismiss()
        } label: {
            Text("Remove Birth Date")
                .font(.subheadline.weight(.semibold))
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
}
