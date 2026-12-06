import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Night-Safe OLED Theme

private enum SleepLiveActivityTheme {
    static let oledBlack = Color.black
    static let warmAmber = Color(red: 0.95, green: 0.67, blue: 0.28)
    static let mutedRed = Color(red: 0.82, green: 0.34, blue: 0.28)
    static let buttonFill = Color(red: 0.82, green: 0.34, blue: 0.28).opacity(0.18)
    static let buttonBorder = Color(red: 0.82, green: 0.34, blue: 0.28).opacity(0.45)
}

// MARK: - Live Activity Widget

struct SleepLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SleepActivityAttributes.self) { context in
            LockScreenSleepBannerView(state: context.state)
                .activityBackgroundTint(SleepLiveActivityTheme.oledBlack)
                .activitySystemActionForegroundColor(SleepLiveActivityTheme.warmAmber)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "moon.zzz.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(SleepLiveActivityTheme.warmAmber)

                            Text("Baby is sleeping")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(SleepLiveActivityTheme.warmAmber)
                        }

                        Text("Started \(context.state.startTime.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(SleepLiveActivityTheme.mutedRed)
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("ELAPSED")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(SleepLiveActivityTheme.mutedRed)

                        Text(context.state.startTime, style: .timer)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(SleepLiveActivityTheme.warmAmber)
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    WakeUpIntentButton()
                        .padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: "moon.zzz.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SleepLiveActivityTheme.warmAmber)
            } compactTrailing: {
                Text(context.state.startTime, style: .timer)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(SleepLiveActivityTheme.warmAmber)
                    .frame(maxWidth: 52, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
            } minimal: {
                Image(systemName: "moon.zzz.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(SleepLiveActivityTheme.warmAmber)
            }
            .keylineTint(SleepLiveActivityTheme.mutedRed)
        }
    }
}

// MARK: - Lock Screen Banner

private struct LockScreenSleepBannerView: View {
    let state: SleepActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "moon.zzz.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SleepLiveActivityTheme.warmAmber)

                    Text("Baby is sleeping")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SleepLiveActivityTheme.warmAmber)
                }

                Text(state.startTime, style: .timer)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(SleepLiveActivityTheme.warmAmber)
                    .lineLimit(1)

                Text("Started \(state.startTime.formatted(date: .omitted, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(SleepLiveActivityTheme.mutedRed)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            WakeUpIntentButton(compact: true)
                .frame(width: 118)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(SleepLiveActivityTheme.oledBlack)
    }
}

// MARK: - Shared Intent Button

private struct WakeUpIntentButton: View {
    var compact: Bool = false

    var body: some View {
        Button(intent: ToggleSleepIntent()) {
            HStack(spacing: 6) {
                Image(systemName: "sunrise.fill")
                    .font(.caption.weight(.semibold))
                Text("Wake Up")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(SleepLiveActivityTheme.warmAmber)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 10 : 9)
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SleepLiveActivityTheme.buttonFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(SleepLiveActivityTheme.buttonBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Previews

#Preview("Lock Screen", as: .content, using: SleepActivityAttributes(eventID: UUID())) {
    SleepLiveActivity()
} contentStates: {
    SleepActivityAttributes.ContentState(
        startTime: .now.addingTimeInterval(-42 * 60),
        isSleeping: true
    )
}

#Preview("Dynamic Island Compact", as: .dynamicIsland(.compact), using: SleepActivityAttributes(eventID: UUID())) {
    SleepLiveActivity()
} contentStates: {
    SleepActivityAttributes.ContentState(
        startTime: .now.addingTimeInterval(-42 * 60),
        isSleeping: true
    )
}

#Preview("Dynamic Island Expanded", as: .dynamicIsland(.expanded), using: SleepActivityAttributes(eventID: UUID())) {
    SleepLiveActivity()
} contentStates: {
    SleepActivityAttributes.ContentState(
        startTime: .now.addingTimeInterval(-42 * 60),
        isSleeping: true
    )
}

#Preview("Dynamic Island Minimal", as: .dynamicIsland(.minimal), using: SleepActivityAttributes(eventID: UUID())) {
    SleepLiveActivity()
} contentStates: {
    SleepActivityAttributes.ContentState(
        startTime: .now.addingTimeInterval(-42 * 60),
        isSleeping: true
    )
}
