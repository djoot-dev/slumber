import AppIntents

/// Exposes Slumber's sleep tracking intent to Siri, Spotlight, Control Center, and the Action Button.
struct SlumberShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ToggleSleepIntent(),
            phrases: [
                "Toggle sleep in \(.applicationName)",
                "Start sleep in \(.applicationName)",
                "Stop sleep in \(.applicationName)",
                "Log sleep in \(.applicationName)"
            ],
            shortTitle: "Toggle Sleep",
            systemImageName: "moon.zzz.fill"
        )

        AppShortcut(
            intent: TogglePauseSleepIntent(),
            phrases: [
                "Pause sleep in \(.applicationName)",
                "Resume sleep in \(.applicationName)"
            ],
            shortTitle: "Pause or Resume Sleep",
            systemImageName: "pause.circle.fill"
        )
    }
}
