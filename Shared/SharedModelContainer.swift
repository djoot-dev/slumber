import Foundation
import SwiftData

/// Provides a shared SwiftData `ModelContainer` backed by the App Group SQLite store
/// so both the main `Slumber` app and `SlumberWidgets` extension share the same data.
final class SharedModelContainer: Sendable {
    static let shared = SharedModelContainer()

    static let appGroupIdentifier = "group.com.djoot-dev.slumber"
    private static let storeFileName = "slumber.sqlite"

    let container: ModelContainer

    private init() {
        let schema = Schema([
            Baby.self,
            TrackingEvent.self
        ])

        let configuration: ModelConfiguration
        if let appGroupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
        ) {
            let storeURL = appGroupURL.appendingPathComponent(Self.storeFileName)
            configuration = ModelConfiguration(
                schema: schema,
                url: storeURL
            )
        } else {
            // Fallback for environments without App Group entitlements (e.g., previews).
            configuration = ModelConfiguration(schema: schema)
        }

        do {
            self.container = try ModelContainer(
                for: schema,
                configurations: [configuration]
            )
        } catch {
            fatalError("Failed to initialize SharedModelContainer: \(error)")
        }
    }
}
