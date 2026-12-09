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
        do {
            self.container = try Self.makeFreshContainer()
        } catch {
            fatalError("Failed to initialize SharedModelContainer: \(error)")
        }
    }

    /// Creates a fresh `ModelContainer` backed by the shared App Group SQLite store.
    ///
    /// Widget and Control extensions use this for each reload so reads always reflect the latest
    /// cross-process commits from the main app instead of a stale `ModelContext` or store row cache.
    static func makeFreshContainer() throws -> ModelContainer {
        let schema = Schema([
            Baby.self,
            TrackingEvent.self
        ])

        let configuration: ModelConfiguration
        if let appGroupURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
        ) {
            let storeURL = appGroupURL.appendingPathComponent(Self.storeFileName)
            // Keep CloudKit explicitly disabled for v1.0 so adding iCloud/CKShare
            // entitlements later does not trigger unintended automatic private-DB migration.
            configuration = ModelConfiguration(
                schema: schema,
                url: storeURL,
                cloudKitDatabase: .none
            )
        } else {
            // Fallback for environments without App Group entitlements (e.g., previews).
            configuration = ModelConfiguration(
                schema: schema,
                cloudKitDatabase: .none
            )
        }

        return try ModelContainer(
            for: schema,
            configurations: [configuration]
        )
    }
}
