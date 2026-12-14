import SwiftUI

/// Side-by-side draggable visual bottles for entering Left & Right pumping output (in ml or oz).
/// Supports both vertical drag and direct tap to set milk level with subtle selection haptics.
struct PumpBottleInputView: View {
    @Binding var leftMl: Int
    @Binding var rightMl: Int
    let unit: VolumeUnit

    /// Optional header title (e.g., `"Pump Output · 14m"`). When `nil`, renders just the two bottles.
    var headerTitle: String? = nil
    var onSkip: (() -> Void)? = nil
    var onSave: (() -> Void)? = nil

    private var totalMl: Int {
        leftMl + rightMl
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let headerTitle {
                HStack {
                    HStack(spacing: 6) {
                        Image(systemName: "waterbottle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(QuickTrackerPalette.pump)

                        Text(headerTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(QuickTrackerPalette.pump)
                    }

                    Spacer()

                    if let onSkip {
                        Button("Skip", action: onSkip)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(SlumberTheme.textSecondary)
                            .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 10) {
                DraggableVolumeBottle(
                    label: String(localized: "Left"),
                    volumeMl: $leftMl,
                    unit: unit,
                    maxMl: VolumeUnit.maxPerSideMl,
                    accentColor: QuickTrackerPalette.pump
                )

                DraggableVolumeBottle(
                    label: String(localized: "Right"),
                    volumeMl: $rightMl,
                    unit: unit,
                    maxMl: VolumeUnit.maxPerSideMl,
                    accentColor: QuickTrackerPalette.pump
                )
            }

            if let onSave {
                Button(action: onSave) {
                    Text("Save \(unit.format(ml: totalMl))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(hex: 0x19080E))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(QuickTrackerPalette.pump)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(headerTitle != nil ? 12 : 0)
        .background {
            if headerTitle != nil {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(QuickTrackerPalette.pump.opacity(0.10))
            }
        }
        .overlay {
            if headerTitle != nil {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(QuickTrackerPalette.pump.opacity(0.34), lineWidth: 1)
            }
        }
    }
}

/// Single draggable visual bottle for adjusting and logging a bottle feed in warm coral.
struct BottleVolumeInputView: View {
    @Binding var volumeMl: Int
    let unit: VolumeUnit
    var headerTitle: String? = String(localized: "Bottle Amount")
    var onCancel: (() -> Void)? = nil
    var onSave: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let headerTitle {
                HStack {
                    HStack(spacing: 6) {
                        BabyBottleIconView(size: 13)
                        Text(headerTitle)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(QuickTrackerPalette.bottle)
                    }

                    Spacer()

                    if let onCancel {
                        Button("Cancel", action: onCancel)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(SlumberTheme.textSecondary)
                            .buttonStyle(.plain)
                    }
                }
            }

            DraggableVolumeBottle(
                label: String(localized: "Bottle"),
                volumeMl: $volumeMl,
                unit: unit,
                maxMl: VolumeUnit.maxBottleMl,
                accentColor: QuickTrackerPalette.bottle
            )

            if let onSave {
                Button(action: onSave) {
                    Text("Log \(unit.format(ml: volumeMl))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(hex: 0x1A0B08))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(QuickTrackerPalette.bottle)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(headerTitle != nil ? 12 : 0)
        .background {
            if headerTitle != nil {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(QuickTrackerPalette.bottle.opacity(0.10))
            }
        }
        .overlay {
            if headerTitle != nil {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(QuickTrackerPalette.bottle.opacity(0.34), lineWidth: 1)
            }
        }
    }
}

struct DraggableVolumeBottle: View {
    let label: String
    @Binding var volumeMl: Int
    let unit: VolumeUnit
    let maxMl: Int
    let accentColor: Color

    private var fillFraction: CGFloat {
        CGFloat(max(0, min(maxMl, volumeMl))) / CGFloat(max(1, maxMl))
    }

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height
            let fillHeight = height * fillFraction

            ZStack {
                // Bottle container surface
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(SlumberTheme.elevatedControl)

                // Subtle dashed measurement ticks at 25%, 50%, 75%
                VStack(spacing: 0) {
                    Spacer()
                    tickLine
                    Spacer()
                    tickLine
                    Spacer()
                    tickLine
                    Spacer()
                }
                .padding(.horizontal, 12)
                .allowsHitTesting(false)

                // Rising liquid fill
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    ZStack(alignment: .top) {
                        LinearGradient(
                            colors: [
                                accentColor.opacity(0.46),
                                accentColor.opacity(0.22)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )

                        if fillHeight > 1 {
                            Rectangle()
                                .fill(accentColor)
                                .frame(height: 2)
                        }
                    }
                    .frame(height: fillHeight)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .allowsHitTesting(false)

                // Labels
                VStack {
                    Text(label.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(SlumberTheme.textSecondary)

                    Spacer()

                    VStack(spacing: 1) {
                        Text(unit.format(ml: volumeMl))
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(SlumberTheme.textPrimary)

                        Text("drag up/down")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(SlumberTheme.textSecondary.opacity(0.85))
                    }
                }
                .padding(.vertical, 10)
                .allowsHitTesting(false)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let ratio = max(0, min(1, (height - value.location.y) / height))
                        let snapped = unit.snap(rawMl: Double(ratio) * Double(maxMl), maxMl: maxMl)
                        if snapped != volumeMl {
                            volumeMl = snapped
                        }
                    }
            )
            .sensoryFeedback(.selection, trigger: volumeMl)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label) volume")
            .accessibilityValue(unit.format(ml: volumeMl))
            .accessibilityAdjustableAction { direction in
                let delta: Double = unit == .oz ? 15 : 5
                switch direction {
                case .increment:
                    volumeMl = unit.snap(rawMl: Double(volumeMl) + delta, maxMl: maxMl)
                case .decrement:
                    volumeMl = unit.snap(rawMl: Double(volumeMl) - delta, maxMl: maxMl)
                @unknown default:
                    break
                }
            }
        }
        .frame(height: 112)
    }

    private var tickLine: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
    }
}
