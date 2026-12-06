# Slumber

An iPhone baby sleep tracker built with SwiftUI, SwiftData, WidgetKit, ActivityKit, and App Intents.

## Features

- **One-Tap Sleep Tracking** — Start, pause/resume, and stop active sleep sessions, or edit past sleep entries.
- **Sleep Predictions** — Estimates the next nap or bedtime (`SleepPredictionEngine`) using pediatric age-based wake-window baselines, blended models, or learned personal sleep history from your baby's profile.
- **Trends & 24-Hour Rhythm** — Multi-day sleep totals and a 24-hour sleep rhythm chart built with Swift Charts, including projected upcoming sleep blocks.
- **Home Screen & Lock Screen Widgets** — `SleepTrackerWidget` displays current sleep state and upcoming predictions.
- **Live Activities** — `SleepLiveActivity` tracks active and paused sleep sessions on the Lock Screen and Dynamic Island.
- **Control Center Controls** — `SleepControlWidget` and `PauseSleepControlWidget` let you toggle or pause/resume sleep directly from Control Center.
- **Siri, Spotlight & Action Button** — `SlumberShortcuts` exposes `ToggleSleepIntent` and `TogglePauseSleepIntent` via App Intents.
- **Shared App Group Storage** — Main app and widget extension share a SwiftData store and profile defaults via `group.com.djoot-dev.slumber`.

## Project Structure

```text
slumber/
├── slumber/                    # Main iOS app target
│   ├── MyApp.swift             # App entry point & SwiftData container setup
│   ├── ContentView.swift       # Home tracking view & session controls
│   ├── TrendsView.swift        # Swift Charts daily totals & 24-hour rhythm
│   ├── EditEventSheet.swift    # Edit or delete logged sleep events
│   ├── BabyProfileSheet.swift  # Baby birth date configuration for predictions
│   ├── SleepChartData.swift    # Chart data aggregation
│   ├── SlumberShortcuts.swift  # Siri / Spotlight / Action Button App Shortcuts
│   └── SlumberTheme.swift      # App color palette & styling
├── SlumberWidgets/             # WidgetKit & Live Activity extension target
│   ├── SlumberWidgetsBundle.swift
│   ├── SleepTrackerWidget.swift
│   ├── SleepLiveActivity.swift
│   └── SleepControlWidget.swift
├── Shared/                     # Code shared between app and widget extension
│   ├── TrackingEvent.swift
│   ├── EventType.swift
│   ├── TrackingManager.swift
│   ├── SharedModelContainer.swift
│   ├── BabyProfileStore.swift
│   ├── SleepActivityAttributes.swift
│   ├── SleepPredictionEngine.swift
│   └── ToggleSleepIntent.swift
└── slumber.xcodeproj
```

## Getting Started

1. Open `slumber.xcodeproj` in Xcode.
2. Select your Apple Developer team in **Signing & Capabilities** for both the `slumber` and `SlumberWidgetsExtension` targets.
3. Ensure the **App Groups** capability (`group.com.djoot-dev.slumber`) is enabled for your signing team, or update the group identifier in `slumber.entitlements`, `SlumberWidgetsExtension.entitlements`, and `Shared/` if needed.
4. Build and run the `slumber` scheme on an iPhone simulator or physical device.

## Tech Stack

- **UI:** SwiftUI, Swift Charts
- **Persistence:** SwiftData (shared via App Group)
- **System Integration:** WidgetKit, ActivityKit (Live Activities), Control Center (`ControlWidget`), App Intents / App Shortcuts
- **Language:** Swift 5
