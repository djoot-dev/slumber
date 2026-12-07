import SwiftData
import SwiftUI

@main
struct MyApp: App {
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
            }
            #else
            ContentView()
                .preferredColorScheme(.dark)
                .modelContainer(SharedModelContainer.shared.container)
            #endif
        }
    }
}
