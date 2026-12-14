import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Night-Safe OLED Theme

private enum PumpLiveActivityTheme {
    static let oledBlack = Color.black
    static let pumpAccent = Color(red: 0.925, green: 0.420, blue: 0.565) // #EC6B90
    static let pumpTint = pumpAccent.opacity(0.16)
    static let pumpBorder = pumpAccent.opacity(0.42)
    static let mutedSecondary = Color(red: 0.72, green: 0.68, blue: 0.64)
}

// MARK: - Pump Live Activity Widget

struct PumpLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PumpActivityAttributes.self) { context in
            LockScreenPumpBannerView(
                attributes: context.attributes,
                state: context.state
            )
            .activityBackgroundTint(PumpLiveActivityTheme.oledBlack)
            .activitySystemActionForegroundColor(PumpLiveActivityTheme.pumpAccent)
        } dynamicIsland: { context in
            let statusTitle = Self.statusTitle(babyName: context.attributes.babyName)

            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "waterbottle.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(PumpLiveActivityTheme.pumpAccent)

                            Text(statusTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(PumpLiveActivityTheme.pumpAccent)
                                .lineLimit(1)
                        }

                        Text("Started \(context.state.startTime.formatted(date: .omitted, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(PumpLiveActivityTheme.mutedSecondary)
                    }
                    .padding(.leading, 4)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("ELAPSED")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(PumpLiveActivityTheme.mutedSecondary)

                        Text(context.state.startTime, style: .timer)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(PumpLiveActivityTheme.pumpAccent)
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.trailing, 4)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    StopPumpIntentButton(attributes: context.attributes)
                        .padding(.top, 6)
                }
            } compactLeading: {
                Image(systemName: "waterbottle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PumpLiveActivityTheme.pumpAccent)
            } compactTrailing: {
                Text(context.state.startTime, style: .timer)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(PumpLiveActivityTheme.pumpAccent)
                    .frame(maxWidth: 52, alignment: .trailing)
                    .multilineTextAlignment(.trailing)
            } minimal: {
                Image(systemName: "waterbottle.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(PumpLiveActivityTheme.pumpAccent)
            }
            .keylineTint(PumpLiveActivityTheme.pumpAccent)
        }
    }

    static func statusTitle(babyName: String) -> String {
        let trimmed = babyName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return String(localized: "Pumping")
        }
        return String(localized: "\(trimmed) · Pumping")
    }
}

// MARK: - Lock Screen Banner

private struct LockScreenPumpBannerView: View {
    let attributes: PumpActivityAttributes
    let state: PumpActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Image(systemName: "waterbottle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PumpLiveActivityTheme.pumpAccent)

                        Text(PumpLiveActivity.statusTitle(babyName: attributes.babyName))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(PumpLiveActivityTheme.pumpAccent)
                            .lineLimit(1)
                    }

                    Text("Started \(state.startTime.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(PumpLiveActivityTheme.mutedSecondary)
                }

                Spacer(minLength: 8)

                Text(state.startTime, style: .timer)
                    .font(.system(size: 30, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(PumpLiveActivityTheme.pumpAccent)
                    .lineLimit(1)
            }

            StopPumpIntentButton(attributes: attributes, compact: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(PumpLiveActivityTheme.oledBlack)
    }
}

// MARK: - Intent Button

private struct StopPumpIntentButton: View {
    let attributes: PumpActivityAttributes
    var compact: Bool = false

    var body: some View {
        Button(intent: StopPumpAndOpenAppIntent(
            babyID: attributes.babyID,
            babyName: attributes.babyName,
            colorToken: attributes.babyColorToken
        )) {
            HStack(spacing: 6) {
                Image(systemName: "stop.fill")
                    .font(.caption.weight(.semibold))
                Text("Stop Pumping")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(PumpLiveActivityTheme.pumpAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 8 : 9)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(PumpLiveActivityTheme.pumpTint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(PumpLiveActivityTheme.pumpBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Previews

#Preview("Lock Screen", as: .content, using: PumpActivityAttributes(eventID: UUID(), babyName: "Maya")) {
    PumpLiveActivity()
} contentStates: {
    PumpActivityAttributes.ContentState(
        startTime: .now.addingTimeInterval(-11 * 60),
        isPumping: true
    )
}

#Preview("Dynamic Island Compact", as: .dynamicIsland(.compact), using: PumpActivityAttributes(eventID: UUID(), babyName: "Maya")) {
    PumpLiveActivity()
} contentStates: {
    PumpActivityAttributes.ContentState(
        startTime: .now.addingTimeInterval(-11 * 60),
        isPumping: true
    )
}
