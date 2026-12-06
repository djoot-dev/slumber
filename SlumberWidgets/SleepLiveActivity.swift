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
                            Image(systemName: context.state.isPaused ? "pause.circle.fill" : "moon.zzz.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(SleepLiveActivityTheme.warmAmber)

                            Text(context.state.isPaused ? "Sleep paused" : "Baby is sleeping")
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
                        Text(context.state.isPaused ? "PAUSED" : "ELAPSED")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(SleepLiveActivityTheme.mutedRed)

                        LiveActivityTimerText(state: context.state)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(
                                context.state.isPaused
                                    ? SleepLiveActivityTheme.warmAmber.opacity(0.7)
                                    : SleepLiveActivityTheme.warmAmber
                            )
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8) {
                        PauseResumeIntentButton(isPaused: context.state.isPaused)
                        WakeUpIntentButton()
                    }
                    .padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: context.state.isPaused ? "pause.circle.fill" : "moon.zzz.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SleepLiveActivityTheme.warmAmber)
            } compactTrailing: {
                LiveActivityTimerText(state: context.state)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(
                        context.state.isPaused
                            ? SleepLiveActivityTheme.warmAmber.opacity(0.7)
                            : SleepLiveActivityTheme.warmAmber
                    )
                    .frame(maxWidth: 52, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
            } minimal: {
                Image(systemName: context.state.isPaused ? "pause.circle.fill" : "moon.zzz.fill")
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
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Image(systemName: state.isPaused ? "pause.circle.fill" : "moon.zzz.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SleepLiveActivityTheme.warmAmber)

                        Text(state.isPaused ? "Sleep paused" : "Baby is sleeping")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SleepLiveActivityTheme.warmAmber)
                    }

                    Text("Started \(state.startTime.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(SleepLiveActivityTheme.mutedRed)
                }

                Spacer(minLength: 8)

                LiveActivityTimerText(state: state)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        state.isPaused
                            ? SleepLiveActivityTheme.warmAmber.opacity(0.7)
                            : SleepLiveActivityTheme.warmAmber
                    )
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                PauseResumeIntentButton(isPaused: state.isPaused, compact: true)
                WakeUpIntentButton(compact: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(SleepLiveActivityTheme.oledBlack)
    }
}

// MARK: - Shared Timer & Intent Buttons

private struct LiveActivityTimerText: View {
    let state: SleepActivityAttributes.ContentState

    var body: some View {
        if state.isPaused, let seconds = state.pausedElapsedSeconds {
            Text(Self.formatDuration(seconds: seconds))
        } else {
            Text(state.effectiveTimerStartDate, style: .timer)
        }
    }

    private static func formatDuration(seconds: Int) -> String {
        let clamped = max(0, seconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let remainingSeconds = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, remainingSeconds)
        }
        return String(format: "%02d:%02d", minutes, remainingSeconds)
    }
}

private struct PauseResumeIntentButton: View {
    let isPaused: Bool
    var compact: Bool = false

    var body: some View {
        Button(intent: TogglePauseSleepIntent()) {
            HStack(spacing: 6) {
                Image(systemName: isPaused ? "play.fill" : "pause.fill")
                    .font(.caption.weight(.semibold))
                Text(isPaused ? "Resume" : "Pause")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(SleepLiveActivityTheme.warmAmber)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 8 : 9)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SleepLiveActivityTheme.warmAmber.opacity(isPaused ? 0.22 : 0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(SleepLiveActivityTheme.warmAmber.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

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
            .padding(.vertical, compact ? 8 : 9)
            .padding(.horizontal, 10)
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
        effectiveTimerStartDate: .now.addingTimeInterval(-42 * 60),
        isSleeping: true,
        isPaused: false,
        pausedElapsedSeconds: nil
    )
}

#Preview("Dynamic Island Compact", as: .dynamicIsland(.compact), using: SleepActivityAttributes(eventID: UUID())) {
    SleepLiveActivity()
} contentStates: {
    SleepActivityAttributes.ContentState(
        startTime: .now.addingTimeInterval(-42 * 60),
        effectiveTimerStartDate: .now.addingTimeInterval(-42 * 60),
        isSleeping: true,
        isPaused: false,
        pausedElapsedSeconds: nil
    )
}

#Preview("Dynamic Island Expanded", as: .dynamicIsland(.expanded), using: SleepActivityAttributes(eventID: UUID())) {
    SleepLiveActivity()
} contentStates: {
    SleepActivityAttributes.ContentState(
        startTime: .now.addingTimeInterval(-42 * 60),
        effectiveTimerStartDate: .now.addingTimeInterval(-42 * 60),
        isSleeping: true,
        isPaused: false,
        pausedElapsedSeconds: nil
    )
}

#Preview("Dynamic Island Minimal", as: .dynamicIsland(.minimal), using: SleepActivityAttributes(eventID: UUID())) {
    SleepLiveActivity()
} contentStates: {
    SleepActivityAttributes.ContentState(
        startTime: .now.addingTimeInterval(-42 * 60),
        effectiveTimerStartDate: .now.addingTimeInterval(-42 * 60),
        isSleeping: true,
        isPaused: false,
        pausedElapsedSeconds: nil
    )
}
