import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Night-Safe OLED Theme

private enum SleepLiveActivityTheme {
    static let oledBlack = Color.black
    static let mutedSecondary = Color(red: 0.72, green: 0.68, blue: 0.64)
}

// MARK: - Live Activity Widget

struct SleepLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SleepActivityAttributes.self) { context in
            let accent = BabyColor.from(token: context.attributes.babyColorToken)
            LockScreenSleepBannerView(
                attributes: context.attributes,
                state: context.state,
                accent: accent
            )
            .activityBackgroundTint(SleepLiveActivityTheme.oledBlack)
            .activitySystemActionForegroundColor(accent.color)
        } dynamicIsland: { context in
            let accent = BabyColor.from(token: context.attributes.babyColorToken)
            let statusTitle = Self.statusTitle(
                babyName: context.attributes.babyName,
                isPaused: context.state.isPaused
            )

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: context.state.isPaused ? "pause.circle.fill" : "moon.zzz.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(accent.color)

                            Text(statusTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(accent.color)
                                .lineLimit(1)
                        }

                        Text("Started \(context.state.startTime.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(SleepLiveActivityTheme.mutedSecondary)
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(context.state.isPaused ? "PAUSED" : "ELAPSED")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(SleepLiveActivityTheme.mutedSecondary)

                        LiveActivityTimerText(state: context.state)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(
                                context.state.isPaused
                                    ? accent.color.opacity(0.7)
                                    : accent.color
                            )
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8) {
                        PauseResumeIntentButton(
                            attributes: context.attributes,
                            isPaused: context.state.isPaused,
                            accent: accent
                        )
                        WakeUpIntentButton(
                            attributes: context.attributes,
                            accent: accent
                        )
                    }
                    .padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: context.state.isPaused ? "pause.circle.fill" : "moon.zzz.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent.color)
            } compactTrailing: {
                LiveActivityTimerText(state: context.state)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(
                        context.state.isPaused
                            ? accent.color.opacity(0.7)
                            : accent.color
                    )
                    .frame(maxWidth: 52, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
            } minimal: {
                Image(systemName: context.state.isPaused ? "pause.circle.fill" : "moon.zzz.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent.color)
            }
            .keylineTint(accent.color)
        }
    }

    static func statusTitle(babyName: String, isPaused: Bool) -> String {
        let trimmed = babyName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return isPaused ? String(localized: "Sleep paused") : String(localized: "Baby is sleeping")
        }
        return isPaused
            ? String(localized: "\(trimmed) · Paused")
            : String(localized: "\(trimmed) is sleeping")
    }
}

// MARK: - Lock Screen Banner

private struct LockScreenSleepBannerView: View {
    let attributes: SleepActivityAttributes
    let state: SleepActivityAttributes.ContentState
    let accent: BabyColor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Image(systemName: state.isPaused ? "pause.circle.fill" : "moon.zzz.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accent.color)

                        Text(SleepLiveActivity.statusTitle(babyName: attributes.babyName, isPaused: state.isPaused))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accent.color)
                            .lineLimit(1)
                    }

                    Text("Started \(state.startTime.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(SleepLiveActivityTheme.mutedSecondary)
                }

                Spacer(minLength: 8)

                LiveActivityTimerText(state: state)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(
                        state.isPaused
                            ? accent.color.opacity(0.7)
                            : accent.color
                    )
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                PauseResumeIntentButton(
                    attributes: attributes,
                    isPaused: state.isPaused,
                    accent: accent,
                    compact: true
                )
                WakeUpIntentButton(
                    attributes: attributes,
                    accent: accent,
                    compact: true
                )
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
    let attributes: SleepActivityAttributes
    let isPaused: Bool
    let accent: BabyColor
    var compact: Bool = false

    var body: some View {
        Button(intent: TogglePauseSleepIntent(
            babyID: attributes.babyID,
            babyName: attributes.babyName,
            colorToken: attributes.babyColorToken
        )) {
            HStack(spacing: 6) {
                Image(systemName: isPaused ? "play.fill" : "pause.fill")
                    .font(.caption.weight(.semibold))
                Text(isPaused ? "Resume" : "Pause")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(accent.color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 8 : 9)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(accent.color.opacity(isPaused ? 0.24 : 0.14))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(accent.color.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct WakeUpIntentButton: View {
    let attributes: SleepActivityAttributes
    let accent: BabyColor
    var compact: Bool = false

    var body: some View {
        Button(intent: ToggleSleepIntent(
            babyID: attributes.babyID,
            babyName: attributes.babyName,
            colorToken: attributes.babyColorToken
        )) {
            HStack(spacing: 6) {
                Image(systemName: "sunrise.fill")
                    .font(.caption.weight(.semibold))
                Text("Wake Up")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(accent.color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 8 : 9)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(accent.tint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(accent.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Previews

#Preview("Lock Screen", as: .content, using: SleepActivityAttributes(eventID: UUID(), babyName: "Maya")) {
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

#Preview("Dynamic Island Compact", as: .dynamicIsland(.compact), using: SleepActivityAttributes(eventID: UUID(), babyName: "Maya")) {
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
