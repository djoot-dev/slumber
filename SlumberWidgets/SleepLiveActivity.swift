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
            let statusTitle = Self.statusTitle(babyName: context.attributes.babyName)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "moon.zzz.fill")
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
                        Text("ELAPSED")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(SleepLiveActivityTheme.mutedSecondary)

                        LiveActivityTimerText(state: context.state)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(accent.color)
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    WakeUpIntentButton(
                        attributes: context.attributes,
                        accent: accent
                    )
                    .padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: "moon.zzz.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(accent.color)
            } compactTrailing: {
                LiveActivityTimerText(state: context.state)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(accent.color)
                    .frame(maxWidth: 52, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
            } minimal: {
                Image(systemName: "moon.zzz.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent.color)
            }
            .keylineTint(accent.color)
        }
    }

    static func statusTitle(babyName: String) -> String {
        let trimmed = babyName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return String(localized: "Baby is sleeping")
        }
        return String(localized: "\(trimmed) is sleeping")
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
                        Image(systemName: "moon.zzz.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accent.color)

                        Text(SleepLiveActivity.statusTitle(babyName: attributes.babyName))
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
                    .foregroundStyle(accent.color)
                    .lineLimit(1)
            }

            WakeUpIntentButton(
                attributes: attributes,
                accent: accent,
                compact: true
            )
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
        Text(state.effectiveTimerStartDate, style: .timer)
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
