import SwiftData
import SwiftUI

@main
struct MyApp: App {
    @UIApplicationDelegateAdaptor(SlumberAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let screenshotScreen = ScreenshotScreen.current {
                ScreenshotRootView(screen: screenshotScreen)
                    .preferredColorScheme(.dark)
                    .modelContainer(ScreenshotDataSeeder.makeContainer(for: screenshotScreen))
            } else {
                ContentView()
                    .preferredColorScheme(.dark)
                    .modelContainer(SharedModelContainer.shared.container)
                    .task {
                        CloudKitSyncManager.shared.start()
                        await SleepNotificationManager.shared.rescheduleAll()
                    }
            }
            #else
            ContentView()
                .preferredColorScheme(.dark)
                .modelContainer(SharedModelContainer.shared.container)
                .task {
                    CloudKitSyncManager.shared.start()
                    await SleepNotificationManager.shared.rescheduleAll()
                }
            #endif
        }
    }
}
