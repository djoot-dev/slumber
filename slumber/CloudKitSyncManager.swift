import ActivityKit
import CloudKit
import Foundation
import Observation
import os
import SwiftData
import WidgetKit

enum CloudSharingError: LocalizedError {
    case iCloudUnavailable
    case shareNotFound
    case missingBabyZone

    var errorDescription: String? {
        switch self {
        case .iCloudUnavailable:
            String(localized: "Sign in to iCloud in Settings to share babies and sync sleep logs.")
        case .shareNotFound:
            String(localized: "Could not find the iCloud share for this baby.")
        case .missingBabyZone:
            String(localized: "Unable to locate the iCloud zone for this baby.")
        }
    }
}

/// Manages two-way CloudKit sync and zone-wide `CKShare` baby sharing using `CKSyncEngine`
/// while keeping SwiftData in the App Group SQLite store as the local source of truth.
@MainActor
@Observable
final class CloudKitSyncManager {
    static let shared = CloudKitSyncManager()

    static let containerIdentifier = "iCloud.com.djoot-dev.slumber"

    private let logger = Logger(subsystem: "com.djoot-dev.slumber", category: "CloudKitSync")

    private static let privateStateKey = "slumber.cloudkit.privateEngineState"
    private static let sharedStateKey = "slumber.cloudkit.sharedEngineState"

    private enum RecordType {
        static let baby = "Baby"
        static let trackingEvent = "TrackingEvent"
    }

    private enum BabyField {
        static let babyID = "babyID"
        static let name = "name"
        static let birthDate = "birthDate"
        static let colorToken = "colorToken"
        static let trackDiapers = "trackDiapers"
        static let trackPumping = "trackPumping"
        static let trackNursing = "trackNursing"
        static let trackBottle = "trackBottle"
        static let createdAt = "createdAt"
        static let updatedAt = "updatedAt"
    }

    private enum EventField {
        static let eventID = "eventID"
        static let babyID = "babyID"
        static let babyRef = "babyRef"
        static let typeRaw = "typeRaw"
        static let startTime = "startTime"
        static let endTime = "endTime"
        static let notes = "notes"
        static let metadataJSON = "metadataJSON"
        static let pausedAt = "pausedAt"
        static let totalPausedDuration = "totalPausedDuration"
        static let updatedAt = "updatedAt"
    }

    let container: CKContainer
    private var privateEngine: CKSyncEngine?
    private var sharedEngine: CKSyncEngine?
    private var privateDelegateBridge: SyncEngineDelegateBridge?
    private var sharedDelegateBridge: SyncEngineDelegateBridge?
    private var localChangeObserver: NSObjectProtocol?
    private var isStarted = false
    private var activeSyncCount = 0

    private(set) var iCloudAccountAvailable = false
    private(set) var isSyncing = false
    private(set) var hasCompletedInitialSync = false
    var shareStatusBannerMessage: String?
    var shareErrorMessage: String?

    /// Returns true on cold launch for any shared baby until the initial CloudKit refresh finishes.
    func isAwaitingInitialRefresh(for baby: Baby) -> Bool {
        baby.isShared && !hasCompletedInitialSync
    }

    private func beginSync() {
        activeSyncCount += 1
        isSyncing = true
    }

    private func endSync() {
        activeSyncCount = max(0, activeSyncCount - 1)
        isSyncing = activeSyncCount > 0
    }

    private var modelContext: ModelContext {
        SharedModelContainer.shared.container.mainContext
    }

    private init() {
        self.container = CKContainer(identifier: Self.containerIdentifier)
    }

    // MARK: - Lifecycle

    /// Initializes the CloudKit sync engines and local-change observer without spawning an extra sync task.
    private func ensureEnginesInitialized() {
        guard !isStarted else { return }
        isStarted = true

        let privateBridge = SyncEngineDelegateBridge(scope: .private, manager: self)
        let sharedBridge = SyncEngineDelegateBridge(scope: .shared, manager: self)
        self.privateDelegateBridge = privateBridge
        self.sharedDelegateBridge = sharedBridge

        let privateConfig = CKSyncEngine.Configuration(
            database: container.privateCloudDatabase,
            stateSerialization: loadEngineState(forKey: Self.privateStateKey),
            delegate: privateBridge
        )
        let sharedConfig = CKSyncEngine.Configuration(
            database: container.sharedCloudDatabase,
            stateSerialization: loadEngineState(forKey: Self.sharedStateKey),
            delegate: sharedBridge
        )

        self.privateEngine = CKSyncEngine(privateConfig)
        self.sharedEngine = CKSyncEngine(sharedConfig)

        localChangeObserver = NotificationCenter.default.addObserver(
            forName: .slumberLocalDataDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.enqueueLocalChangesAndSync()
            }
        }
    }

    func start() {
        guard !isStarted else { return }
        ensureEnginesInitialized()

        Task {
            await performFullRefresh(markInitialSyncComplete: true)
        }
    }

    func handleSceneDidBecomeActive() {
        guard isStarted else {
            start()
            return
        }
        Task {
            await performFullRefresh(markInitialSyncComplete: false)
        }
    }

    func handleRemoteNotification() async {
        ensureEnginesInitialized()
        await refreshAccountStatus()
        guard iCloudAccountAvailable else { return }
        await enqueueLocalChangesAndSync()
        await fetchAllRemoteChanges()
    }

    /// Performs a full two-way sync including direct zone fetches for shared babies so both
    /// automatic refreshes and pull-to-refresh recover even if an incremental `CKSyncEngine` change token fell behind.
    func forceFullSync() async {
        ensureEnginesInitialized()
        await performFullRefresh(markInitialSyncComplete: true)
    }

    private func performFullRefresh(markInitialSyncComplete: Bool) async {
        defer {
            if markInitialSyncComplete {
                hasCompletedInitialSync = true
            }
        }

        await refreshAccountStatus()
        guard iCloudAccountAvailable else { return }

        beginSync()
        defer { endSync() }

        await enqueueLocalChangesAndSync()
        await fetchAllRemoteChanges()
        await refreshSharedZonesDirectly()
    }

    private func refreshSharedZonesDirectly() async {
        let babies = (try? modelContext.fetch(FetchDescriptor<Baby>())) ?? []
        var didRemoveRevoked = false
        for baby in babies where !baby.isOwnedByCurrentUser {
            let zID = zoneID(for: baby)
            do {
                _ = try await fetchSharedZoneRecordsDirectly(zoneID: zID)
            } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
                if removeLocalBaby(for: zID) {
                    didRemoveRevoked = true
                }
            } catch {
                logger.error("Direct shared zone refresh failed for \(zID.zoneName, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        if didRemoveRevoked {
            try? modelContext.save()
            reloadSystemExtensions()
        }
    }

    func refreshAccountStatus() async {
        do {
            let status = try await container.accountStatus()
            iCloudAccountAvailable = (status == .available)
        } catch {
            iCloudAccountAvailable = false
        }
    }

    // MARK: - Zone-Wide Sharing

    /// Prepares or fetches the zone-wide `CKShare` for a baby so it can be presented in `UICloudSharingController`.
    func prepareShare(for baby: Baby) async throws -> (CKShare, CKContainer) {
        await refreshAccountStatus()
        guard iCloudAccountAvailable else {
            throw CloudSharingError.iCloudUnavailable
        }

        let zoneID = zoneID(for: baby)

        if !baby.isOwnedByCurrentUser {
            let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
            let record = try await container.sharedCloudDatabase.record(for: shareID)
            guard let share = record as? CKShare else {
                throw CloudSharingError.shareNotFound
            }
            return (share, container)
        }

        // Ensure zone exists and baby + events are uploaded so recipients see data immediately.
        let zone = CKRecordZone(zoneID: zoneID)
        _ = try await container.privateCloudDatabase.save(zone)

        try await uploadBabyAndEventsDirectly(baby: baby, zoneID: zoneID)

        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        do {
            let existing = try await container.privateCloudDatabase.record(for: shareID)
            if let share = existing as? CKShare {
                share[CKShare.SystemFieldKey.title] = baby.displayName()
                baby.isSharedWithOthers = true
                try? modelContext.save()
                return (share, container)
            }
        } catch let error as CKError where error.code == .unknownItem {
            // No share yet; create a new zone-wide share below.
        }

        let share = CKShare(recordZoneID: zoneID)
        share[CKShare.SystemFieldKey.title] = baby.displayName()
        share.publicPermission = .none

        let savedRecord = try await container.privateCloudDatabase.save(share)
        guard let savedShare = savedRecord as? CKShare else {
            throw CloudSharingError.shareNotFound
        }

        baby.isSharedWithOthers = true
        baby.updatedAt = Date()
        try? modelContext.save()

        return (savedShare, container)
    }

    /// Accepts an incoming CloudKit share invitation and pulls the shared baby into SwiftData.
    func acceptShare(metadata: CKShare.Metadata) async {
        ensureEnginesInitialized()
        await refreshAccountStatus()

        guard iCloudAccountAvailable else {
            shareErrorMessage = CloudSharingError.iCloudUnavailable.localizedDescription
            return
        }

        beginSync()
        defer { endSync() }

        do {
            let acceptedShare = try await container.accept(metadata)
            let zoneID = acceptedShare.recordID.zoneID
            clearPendingLeaveDeletion(for: zoneID)
            let fetched = try await fetchSharedZoneWithRetry(zoneID: zoneID)
            do {
                try await sharedEngine?.fetchChanges(
                    CKSyncEngine.FetchChangesOptions(scope: .zoneIDs([zoneID]))
                )
            } catch {
                logger.error("sharedEngine fetchChanges after acceptShare failed: \(error.localizedDescription, privacy: .public)")
            }
            if fetched || hasLocalBaby(for: zoneID) {
                shareStatusBannerMessage = String(localized: "Shared baby added to Slumber.")
            } else {
                shareErrorMessage = String(localized: "The share was accepted, but no baby profile was found in iCloud yet. Ask the owner to open Slumber and try again in a moment.")
            }
        } catch let error as CKError where error.code == .alreadyShared {
            let zoneID = metadata.share.recordID.zoneID
            clearPendingLeaveDeletion(for: zoneID)
            let fetched = (try? await fetchSharedZoneWithRetry(zoneID: zoneID)) ?? false
            do {
                try await sharedEngine?.fetchChanges(
                    CKSyncEngine.FetchChangesOptions(scope: .zoneIDs([zoneID]))
                )
            } catch {
                logger.error("sharedEngine fetchChanges after alreadyShared failed: \(error.localizedDescription, privacy: .public)")
            }
            if fetched || hasLocalBaby(for: zoneID) {
                shareStatusBannerMessage = String(localized: "This baby is already shared with you.")
            } else {
                shareErrorMessage = String(localized: "This share is already accepted, but no baby profile was found in iCloud yet. Ask the owner to open Slumber and try again in a moment.")
            }
        } catch {
            logger.error("acceptShare failed: \(error.localizedDescription, privacy: .public)")
            shareErrorMessage = String(localized: "Couldn't accept baby share: \(error.localizedDescription)")
        }
    }

    func handleShareSaved(for baby: Baby) {
        baby.isSharedWithOthers = true
        baby.updatedAt = Date()
        try? modelContext.save()
    }

    func handleShareStopped(for baby: Baby) {
        if baby.isOwnedByCurrentUser {
            baby.isSharedWithOthers = false
            baby.updatedAt = Date()
            try? modelContext.save()
        } else {
            Task {
                try? await TrackingManager.shared.deleteBaby(baby)
            }
        }
    }

    // MARK: - Enqueue Local Changes

    func enqueueLocalChangesAndSync() async {
        guard isStarted, iCloudAccountAvailable else { return }

        // 1. Handle queued deletions (including those made from widgets/Control Center).
        let pendingDeletions = CloudSyncChangeQueue.loadAll()
        var processedDeletions: Set<CloudSyncPendingDeletion> = []

        for deletion in pendingDeletions {
            let zoneID = CKRecordZone.ID(
                zoneName: deletion.zoneName,
                ownerName: deletion.zoneOwnerName ?? CKCurrentUserDefaultName
            )
            switch deletion.kind {
            case .eventRecord:
                guard let recordName = deletion.recordName else {
                    processedDeletions.insert(deletion)
                    continue
                }
                let recordID = CKRecord.ID(recordName: recordName, zoneID: zoneID)
                let engine = deletion.isOwnedByCurrentUser ? privateEngine : sharedEngine
                engine?.state.add(pendingRecordZoneChanges: [.deleteRecord(recordID)])
                processedDeletions.insert(deletion)

            case .ownedBabyZone:
                privateEngine?.state.add(pendingDatabaseChanges: [.deleteZone(zoneID)])
                processedDeletions.insert(deletion)

            case .leaveSharedBabyZone:
                // Leaving a shared baby deletes the participant's copy of the zone-wide CKShare.
                let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
                do {
                    _ = try await container.sharedCloudDatabase.deleteRecord(withID: shareID)
                    processedDeletions.insert(deletion)
                } catch let error as CKError where error.code == .unknownItem || error.code == .zoneNotFound {
                    processedDeletions.insert(deletion)
                } catch {
                    // Keep queued to retry on next foreground.
                }
            }
        }
        CloudSyncChangeQueue.remove(processedDeletions)

        // 2. Enqueue unsynced babies and events.
        let babies = (try? modelContext.fetch(FetchDescriptor<Baby>())) ?? []
        var privateZoneCreates: [CKRecordZone] = []
        var privateRecordSaves: [CKRecord.ID] = []
        var sharedRecordSaves: [CKRecord.ID] = []

        for baby in babies {
            // Avoid creating empty CloudKit zones for untouched first-launch placeholders.
            if baby.isUntouchedPlaceholder && !baby.isSharedWithOthers {
                continue
            }

            let zID = zoneID(for: baby)
            if baby.needsCloudSync {
                let recordID = CKRecord.ID(recordName: baby.cloudRecordName, zoneID: zID)
                if baby.isOwnedByCurrentUser {
                    privateZoneCreates.append(CKRecordZone(zoneID: zID))
                    privateRecordSaves.append(recordID)
                } else {
                    sharedRecordSaves.append(recordID)
                }
            }

            for event in baby.events ?? [] where event.needsCloudSync {
                let eventRecordID = CKRecord.ID(recordName: event.cloudRecordName, zoneID: zID)
                if baby.isOwnedByCurrentUser {
                    privateZoneCreates.append(CKRecordZone(zoneID: zID))
                    privateRecordSaves.append(eventRecordID)
                } else {
                    sharedRecordSaves.append(eventRecordID)
                }
            }
        }

        if !privateZoneCreates.isEmpty {
            let uniqueZones = Dictionary(grouping: privateZoneCreates, by: \.zoneID).compactMap { $0.value.first }
            privateEngine?.state.add(pendingDatabaseChanges: uniqueZones.map { .saveZone($0) })
        }
        if !privateRecordSaves.isEmpty {
            privateEngine?.state.add(pendingRecordZoneChanges: privateRecordSaves.map { .saveRecord($0) })
        }
        if !sharedRecordSaves.isEmpty {
            sharedEngine?.state.add(pendingRecordZoneChanges: sharedRecordSaves.map { .saveRecord($0) })
        }

        if !privateZoneCreates.isEmpty || !privateRecordSaves.isEmpty || !processedDeletions.isEmpty {
            do {
                try await privateEngine?.sendChanges()
            } catch {
                logger.error("privateEngine sendChanges failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        if !sharedRecordSaves.isEmpty || !processedDeletions.isEmpty {
            do {
                try await sharedEngine?.sendChanges()
            } catch {
                logger.error("sharedEngine sendChanges failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func fetchAllRemoteChanges() async {
        guard isStarted, iCloudAccountAvailable else { return }
        beginSync()
        defer { endSync() }

        do {
            try await privateEngine?.fetchChanges()
        } catch {
            logger.error("privateEngine fetchChanges failed: \(error.localizedDescription, privacy: .public)")
        }

        var sharedFetchFailed = false
        do {
            try await sharedEngine?.fetchChanges()
        } catch {
            sharedFetchFailed = true
            logger.error("sharedEngine fetchChanges failed: \(error.localizedDescription, privacy: .public)")
        }

        // Explicitly fetch all known local zones as well: CloudKit's sharedCloudDatabase
        // database-level change token can miss record updates inside already-accepted shared zones.
        let babies = (try? modelContext.fetch(FetchDescriptor<Baby>())) ?? []
        let ownedZoneIDs = babies
            .filter { $0.isOwnedByCurrentUser && (!$0.isUntouchedPlaceholder || $0.isSharedWithOthers) }
            .map { zoneID(for: $0) }
        let sharedZoneIDs = babies
            .filter { !$0.isOwnedByCurrentUser }
            .map { zoneID(for: $0) }

        if !ownedZoneIDs.isEmpty {
            do {
                try await privateEngine?.fetchChanges(
                    CKSyncEngine.FetchChangesOptions(scope: .zoneIDs(ownedZoneIDs))
                )
            } catch {
                logger.error("privateEngine zone fetchChanges failed: \(error.localizedDescription, privacy: .public)")
            }
        }

        if !sharedZoneIDs.isEmpty {
            do {
                try await sharedEngine?.fetchChanges(
                    CKSyncEngine.FetchChangesOptions(scope: .zoneIDs(sharedZoneIDs))
                )
            } catch {
                sharedFetchFailed = true
                logger.error("sharedEngine zone fetchChanges failed: \(error.localizedDescription, privacy: .public)")
            }
        }

        if sharedFetchFailed {
            var didRemoveRevoked = false
            for zID in sharedZoneIDs {
                do {
                    _ = try await fetchSharedZoneRecordsDirectly(zoneID: zID)
                } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
                    if removeLocalBaby(for: zID) {
                        didRemoveRevoked = true
                    }
                } catch {
                    logger.error("Fallback direct shared zone fetch failed for \(zID.zoneName, privacy: .public): \(error.localizedDescription, privacy: .public)")
                }
            }
            if didRemoveRevoked {
                try? modelContext.save()
                reloadSystemExtensions()
            }
        }

        // Discover any shared zones in iCloud that are not yet present locally (e.g. accepted on another device).
        let pendingLeaves = Set(
            CloudSyncChangeQueue.loadAll()
                .filter { $0.kind == .leaveSharedBabyZone }
                .map(\.zoneName)
        )
        let localSharedZoneNames = Set(sharedZoneIDs.map(\.zoneName))
        if let remoteSharedZones = try? await container.sharedCloudDatabase.allRecordZones() {
            for zone in remoteSharedZones where !localSharedZoneNames.contains(zone.zoneID.zoneName) && !pendingLeaves.contains(zone.zoneID.zoneName) {
                do {
                    _ = try await fetchSharedZoneRecordsDirectly(zoneID: zone.zoneID)
                } catch {
                    logger.error("Direct fetch for newly discovered shared zone \(zone.zoneID.zoneName, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    // MARK: - CKSyncEngine Event Handling

    fileprivate func handleEngineEvent(_ event: CKSyncEngine.Event, scope: CKDatabase.Scope, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let stateUpdate):
            saveEngineState(
                stateUpdate.stateSerialization,
                forKey: scope == .private ? Self.privateStateKey : Self.sharedStateKey
            )

        case .accountChange(let accountChange):
            switch accountChange.changeType {
            case .signIn:
                iCloudAccountAvailable = true
                Task.detached { [weak self] in
                    await self?.enqueueLocalChangesAndSync()
                    await self?.fetchAllRemoteChanges()
                }
            case .signOut:
                iCloudAccountAvailable = false
            case .switchAccounts:
                Task.detached { [weak self] in
                    await self?.refreshAccountStatus()
                    await self?.fetchAllRemoteChanges()
                }
            @unknown default:
                break
            }

        case .fetchedDatabaseChanges(let fetchedDatabaseChanges):
            var didMutate = false
            for deletion in fetchedDatabaseChanges.deletions {
                if removeLocalBaby(for: deletion.zoneID) {
                    didMutate = true
                }
            }
            if didMutate {
                try? modelContext.save()
                reloadSystemExtensions()
            }

        case .fetchedRecordZoneChanges(let fetchedChanges):
            var didMutate = false

            // Apply Baby records before TrackingEvent records so relationships resolve cleanly.
            let sortedModifications = fetchedChanges.modifications.sorted { lhs, rhs in
                if lhs.record.recordType == rhs.record.recordType { return false }
                return lhs.record.recordType == RecordType.baby
            }

            for modification in sortedModifications {
                if applyRemoteRecord(modification.record, scope: scope) {
                    didMutate = true
                }
            }

            for deletion in fetchedChanges.deletions {
                if applyRemoteDeletion(recordID: deletion.recordID, recordType: deletion.recordType) {
                    didMutate = true
                }
            }

            if didMutate {
                reconcileDuplicateActiveSleeps()
                try? modelContext.save()
                reloadSystemExtensions()
            }

        case .sentRecordZoneChanges(let sentChanges):
            var didMutate = false
            var didApplyRemoteChange = false
            for savedRecord in sentChanges.savedRecords {
                if markLocalRecordSynced(savedRecord) {
                    didMutate = true
                }
            }

            for failedSave in sentChanges.failedRecordSaves {
                logger.error("Failed to save record \(failedSave.record.recordID.recordName, privacy: .public) in \(scope == .private ? "private" : "shared", privacy: .public) DB: \(failedSave.error.localizedDescription, privacy: .public) (code \(failedSave.error.code.rawValue))")
                switch failedSave.error.code {
                case .serverRecordChanged:
                    if let serverRecord = failedSave.error.serverRecord {
                        let resolution = resolveServerRecordConflict(serverRecord, scope: scope, syncEngine: syncEngine)
                        if resolution.didMutate {
                            didMutate = true
                        }
                        if resolution.didApplyRemote {
                            didApplyRemoteChange = true
                        }
                    }
                case .unknownItem:
                    if clearLocalSystemFields(for: failedSave.record.recordID) {
                        didMutate = true
                        syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(failedSave.record.recordID)])
                    }
                case .zoneNotFound:
                    if scope == .private {
                        let zone = CKRecordZone(zoneID: failedSave.record.recordID.zoneID)
                        syncEngine.state.add(pendingDatabaseChanges: [.saveZone(zone)])
                        syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(failedSave.record.recordID)])
                    }
                case .batchRequestFailed:
                    syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(failedSave.record.recordID)])
                default:
                    break
                }
            }

            if didApplyRemoteChange {
                reconcileDuplicateActiveSleeps()
            }
            if didMutate {
                try? modelContext.save()
            }
            if didApplyRemoteChange {
                reloadSystemExtensions()
            }

        case .sentDatabaseChanges, .willFetchChanges, .willFetchRecordZoneChanges,
             .didFetchRecordZoneChanges, .didFetchChanges, .willSendChanges, .didSendChanges:
            break

        @unknown default:
            break
        }
    }

    fileprivate func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        scope: CKDatabase.Scope,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let changeScope = context.options.scope
        let pendingChanges = syncEngine.state.pendingRecordZoneChanges.filter { changeScope.contains($0) }
        guard !pendingChanges.isEmpty else { return nil }

        var missingRecordIDs: [CKRecord.ID] = []
        let batch = await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pendingChanges) { recordID in
            if let record = await self.makeCKRecord(for: recordID) {
                return record
            }
            missingRecordIDs.append(recordID)
            return nil
        }
        if !missingRecordIDs.isEmpty {
            syncEngine.state.remove(pendingRecordZoneChanges: missingRecordIDs.map { .saveRecord($0) })
        }
        return batch
    }

    // MARK: - Record Serialization

    private func zoneID(for baby: Baby) -> CKRecordZone.ID {
        let ownerName = baby.isOwnedByCurrentUser
            ? CKCurrentUserDefaultName
            : (baby.cloudZoneOwnerName ?? CKCurrentUserDefaultName)
        return CKRecordZone.ID(zoneName: baby.resolvedCloudZoneName, ownerName: ownerName)
    }

    private func makeCKRecord(for recordID: CKRecord.ID) -> CKRecord? {
        if recordID.recordName.hasPrefix("baby-"),
           let uuid = UUID(uuidString: String(recordID.recordName.dropFirst("baby-".count))) {
            let descriptor = FetchDescriptor<Baby>(predicate: #Predicate { $0.id == uuid })
            guard let baby = try? modelContext.fetch(descriptor).first else { return nil }
            return makeBabyCKRecord(for: baby, zoneID: recordID.zoneID)
        }

        if recordID.recordName.hasPrefix("event-"),
           let uuid = UUID(uuidString: String(recordID.recordName.dropFirst("event-".count))) {
            let descriptor = FetchDescriptor<TrackingEvent>(predicate: #Predicate { $0.id == uuid })
            guard let event = try? modelContext.fetch(descriptor).first,
                  let baby = event.baby else { return nil }
            return makeEventCKRecord(for: event, baby: baby, zoneID: recordID.zoneID)
        }

        return nil
    }

    private func makeBabyCKRecord(for baby: Baby, zoneID: CKRecordZone.ID) -> CKRecord {
        let recordID = CKRecord.ID(recordName: baby.cloudRecordName, zoneID: zoneID)
        let record = makeRecord(type: RecordType.baby, recordID: recordID, systemFields: baby.cloudSystemFields)
        record[BabyField.babyID] = baby.id.uuidString as CKRecordValue
        record[BabyField.name] = baby.name as CKRecordValue
        record[BabyField.birthDate] = baby.birthDate as CKRecordValue?
        record[BabyField.colorToken] = baby.colorToken as CKRecordValue
        record[BabyField.trackDiapers] = Int64(baby.trackDiapers ? 1 : 0) as CKRecordValue
        record[BabyField.trackPumping] = Int64(baby.trackPumping ? 1 : 0) as CKRecordValue
        record[BabyField.trackNursing] = Int64(baby.trackNursing ? 1 : 0) as CKRecordValue
        record[BabyField.trackBottle] = Int64(baby.trackBottle ? 1 : 0) as CKRecordValue
        record[BabyField.createdAt] = baby.createdAt as CKRecordValue
        record[BabyField.updatedAt] = baby.updatedAt as CKRecordValue
        return record
    }

    private func makeEventCKRecord(for event: TrackingEvent, baby: Baby, zoneID: CKRecordZone.ID) -> CKRecord {
        let recordID = CKRecord.ID(recordName: event.cloudRecordName, zoneID: zoneID)
        let babyRecordID = CKRecord.ID(recordName: baby.cloudRecordName, zoneID: zoneID)
        let record = makeRecord(type: RecordType.trackingEvent, recordID: recordID, systemFields: event.cloudSystemFields)
        record[EventField.eventID] = event.id.uuidString as CKRecordValue
        record[EventField.babyID] = baby.id.uuidString as CKRecordValue
        record[EventField.babyRef] = CKRecord.Reference(recordID: babyRecordID, action: .deleteSelf)
        record[EventField.typeRaw] = event.type.rawValue as CKRecordValue
        record[EventField.startTime] = event.startTime as CKRecordValue
        record[EventField.endTime] = event.endTime as CKRecordValue?
        record[EventField.notes] = event.notes as CKRecordValue?
        if let jsonData = try? JSONEncoder().encode(event.metadata),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            record[EventField.metadataJSON] = jsonString as CKRecordValue
        }
        record[EventField.pausedAt] = event.pausedAt as CKRecordValue?
        record[EventField.totalPausedDuration] = event.totalPausedDuration as CKRecordValue
        record[EventField.updatedAt] = event.updatedAt as CKRecordValue
        return record
    }

    private func uploadBabyAndEventsDirectly(baby: Baby, zoneID: CKRecordZone.ID) async throws {
        // 1. Save the Baby record first so event `babyRef` references always resolve cleanly,
        //    resolving `.serverRecordChanged` if a co-parent updated the baby remotely.
        let babyRecord = makeBabyCKRecord(for: baby, zoneID: zoneID)
        let (babySaveResults, _) = try await container.privateCloudDatabase.modifyRecords(
            saving: [babyRecord],
            deleting: [],
            savePolicy: .changedKeys,
            atomically: false
        )

        if let babyResult = babySaveResults[babyRecord.recordID] {
            switch babyResult {
            case .success(let savedRecord):
                _ = markLocalRecordSynced(savedRecord)
            case .failure(let error):
                if let ckError = error as? CKError,
                   ckError.code == .serverRecordChanged,
                   let serverRecord = ckError.serverRecord {
                    let remoteUpdatedAt = (serverRecord[BabyField.updatedAt] as? Date) ?? serverRecord.modificationDate ?? .distantPast
                    if baby.needsCloudSync && baby.updatedAt > remoteUpdatedAt {
                        baby.cloudSystemFields = encodeSystemFields(of: serverRecord)
                        let retryRecord = makeBabyCKRecord(for: baby, zoneID: zoneID)
                        let savedRetry = try await container.privateCloudDatabase.save(retryRecord)
                        _ = markLocalRecordSynced(savedRetry)
                    } else {
                        _ = applyRemoteRecord(serverRecord, scope: .private)
                    }
                } else {
                    try? modelContext.save()
                    throw error
                }
            }
        }
        try? modelContext.save()

        // 2. Upload events in chunks of 300 to stay safely below CloudKit's 400-record per-request limit.
        let eventRecords = (baby.events ?? []).map { makeEventCKRecord(for: $0, baby: baby, zoneID: zoneID) }
        guard !eventRecords.isEmpty else { return }

        let batchSize = 300
        for startIndex in stride(from: 0, to: eventRecords.count, by: batchSize) {
            let endIndex = min(startIndex + batchSize, eventRecords.count)
            let chunk = Array(eventRecords[startIndex..<endIndex])
            let (saveResults, _) = try await container.privateCloudDatabase.modifyRecords(
                saving: chunk,
                deleting: [],
                savePolicy: .changedKeys,
                atomically: false
            )
            for (_, result) in saveResults {
                if case .success(let savedRecord) = result {
                    _ = markLocalRecordSynced(savedRecord)
                }
            }
        }
        try? modelContext.save()
    }

    private func fetchSharedZoneWithRetry(zoneID: CKRecordZone.ID) async throws -> Bool {
        let retryDelays: [Duration] = [.seconds(1), .seconds(2)]

        for attempt in 0...retryDelays.count {
            do {
                if try await fetchSharedZoneRecordsDirectly(zoneID: zoneID) {
                    return true
                }
            } catch let error as CKError where error.code == .zoneNotFound && attempt < retryDelays.count {
                // CloudKit can take a moment to make a newly accepted share zone visible.
            } catch {
                if attempt == retryDelays.count {
                    throw error
                }
            }

            if attempt < retryDelays.count {
                try? await Task.sleep(for: retryDelays[attempt])
            }
        }

        return hasLocalBaby(for: zoneID)
    }

    /// Fetches all live records for a specific shared zone directly from CloudKit so accepting a share
    /// or recovering from a fallen-behind change token reconciles additions, edits, and remote deletions.
    private func fetchSharedZoneRecordsDirectly(zoneID: CKRecordZone.ID) async throws -> Bool {
        var changeToken: CKServerChangeToken?
        var fetchedRecords: [CKRecord] = []
        var deletedRecords: [(recordID: CKRecord.ID, recordType: CKRecord.RecordType)] = []
        var moreComing = true

        while moreComing {
            let page = try await container.sharedCloudDatabase.recordZoneChanges(
                inZoneWith: zoneID,
                since: changeToken
            )
            for (_, result) in page.modificationResultsByID {
                if case .success(let modification) = result {
                    fetchedRecords.append(modification.record)
                }
            }
            for deletion in page.deletions {
                deletedRecords.append((deletion.recordID, deletion.recordType))
            }
            changeToken = page.changeToken
            moreComing = page.moreComing
        }

        let sortedRecords = fetchedRecords.sorted { lhs, rhs in
            if lhs.recordType == rhs.recordType { return false }
            return lhs.recordType == RecordType.baby
        }

        var didMutate = false
        for record in sortedRecords {
            if applyRemoteRecord(record, scope: .shared) {
                didMutate = true
            }
        }

        for deletion in deletedRecords {
            if applyRemoteDeletion(recordID: deletion.recordID, recordType: deletion.recordType) {
                didMutate = true
            }
        }

        // Because we fetched a full snapshot (`since: nil`), prune any local events for this shared baby
        // that no longer exist on the server and do not have pending local edits.
        let fetchedBabyRecord = sortedRecords.contains(where: { $0.recordType == RecordType.baby })
        if fetchedBabyRecord {
            let remoteEventIDs = Set(
                sortedRecords.compactMap { record -> UUID? in
                    guard record.recordType == RecordType.trackingEvent,
                          let idString = record[EventField.eventID] as? String else { return nil }
                    return UUID(uuidString: idString)
                }
            )
            let babies = (try? modelContext.fetch(FetchDescriptor<Baby>())) ?? []
            if let localBaby = babies.first(where: { $0.resolvedCloudZoneName == zoneID.zoneName && !$0.isOwnedByCurrentUser }) {
                for event in localBaby.events ?? [] where !remoteEventIDs.contains(event.id) && !event.needsCloudSync {
                    modelContext.delete(event)
                    didMutate = true
                }
            }
        }

        if didMutate {
            reconcileDuplicateActiveSleeps()
            try? modelContext.save()
            reloadSystemExtensions()
        }

        return fetchedBabyRecord || hasLocalBaby(for: zoneID)
    }

    private func hasLocalBaby(for zoneID: CKRecordZone.ID) -> Bool {
        let babies = (try? modelContext.fetch(FetchDescriptor<Baby>())) ?? []
        return babies.contains(where: { $0.resolvedCloudZoneName == zoneID.zoneName })
    }

    // MARK: - Remote -> Local Application

    private func applyRemoteRecord(_ record: CKRecord, scope: CKDatabase.Scope) -> Bool {
        if record.recordType == CKRecord.SystemType.share {
            // Update shared badge for the baby matching this zone.
            let zoneName = record.recordID.zoneID.zoneName
            let babies = (try? modelContext.fetch(FetchDescriptor<Baby>())) ?? []
            if let match = babies.first(where: { $0.resolvedCloudZoneName == zoneName }) {
                let share = record as? CKShare
                let hasPublicAccess = (share?.publicPermission ?? .none) != .none
                match.isSharedWithOthers = (share?.participants.count ?? 0) > 1 || hasPublicAccess || scope == .shared
                return true
            }
            return false
        }

        switch record.recordType {
        case RecordType.baby:
            return applyRemoteBabyRecord(record, scope: scope)
        case RecordType.trackingEvent:
            return applyRemoteEventRecord(record)
        default:
            return false
        }
    }

    private func applyRemoteBabyRecord(_ record: CKRecord, scope: CKDatabase.Scope) -> Bool {
        guard let idString = record[BabyField.babyID] as? String,
              let babyID = UUID(uuidString: idString) else { return false }

        let remoteUpdatedAt = (record[BabyField.updatedAt] as? Date) ?? record.modificationDate ?? Date()
        let isOwned = (scope == .private)
        let zoneID = record.recordID.zoneID
        let encodedFields = encodeSystemFields(of: record)

        let descriptor = FetchDescriptor<Baby>(predicate: #Predicate { $0.id == babyID })
        if let existing = try? modelContext.fetch(descriptor).first {
            if existing.needsCloudSync && existing.updatedAt > remoteUpdatedAt {
                return false
            }
            existing.name = (record[BabyField.name] as? String) ?? existing.name
            existing.birthDate = record[BabyField.birthDate] as? Date
            existing.colorToken = (record[BabyField.colorToken] as? String) ?? existing.colorToken
            if let trackDiapers = record[BabyField.trackDiapers] as? Int64 {
                existing.trackDiapers = trackDiapers != 0
            }
            if let trackPumping = record[BabyField.trackPumping] as? Int64 {
                existing.trackPumping = trackPumping != 0
            }
            if let trackNursing = record[BabyField.trackNursing] as? Int64 {
                existing.trackNursing = trackNursing != 0
            }
            if let trackBottle = record[BabyField.trackBottle] as? Int64 {
                existing.trackBottle = trackBottle != 0
            }
            existing.cloudZoneName = zoneID.zoneName
            existing.cloudZoneOwnerName = isOwned ? nil : zoneID.ownerName
            existing.isOwnedByCurrentUser = isOwned
            if !isOwned {
                existing.isSharedWithOthers = true
            }
            existing.cloudSystemFields = encodedFields
            existing.updatedAt = remoteUpdatedAt
            existing.needsCloudSync = false
            return true
        }

        // If the user only has an untouched first-launch default placeholder, replace it with the incoming baby.
        removeUntouchedPlaceholderBabiesIfNeeded()

        let baby = Baby(
            id: babyID,
            name: (record[BabyField.name] as? String) ?? "",
            birthDate: record[BabyField.birthDate] as? Date,
            colorToken: (record[BabyField.colorToken] as? String) ?? BabyColor.amber.rawValue,
            createdAt: (record[BabyField.createdAt] as? Date) ?? Date(),
            trackDiapers: ((record[BabyField.trackDiapers] as? Int64) ?? 0) != 0,
            trackPumping: ((record[BabyField.trackPumping] as? Int64) ?? 0) != 0,
            trackNursing: ((record[BabyField.trackNursing] as? Int64) ?? 0) != 0,
            trackBottle: ((record[BabyField.trackBottle] as? Int64) ?? 0) != 0,
            cloudZoneName: zoneID.zoneName,
            cloudZoneOwnerName: isOwned ? nil : zoneID.ownerName,
            isSharedWithOthers: !isOwned,
            isOwnedByCurrentUser: isOwned,
            cloudSystemFields: encodedFields,
            updatedAt: remoteUpdatedAt,
            needsCloudSync: false
        )
        modelContext.insert(baby)
        return true
    }

    private func applyRemoteEventRecord(_ record: CKRecord) -> Bool {
        guard let idString = record[EventField.eventID] as? String,
              let eventID = UUID(uuidString: idString),
              let babyIDString = record[EventField.babyID] as? String,
              let babyID = UUID(uuidString: babyIDString),
              let typeRaw = record[EventField.typeRaw] as? String,
              let type = EventType(rawValue: typeRaw),
              let startTime = record[EventField.startTime] as? Date else {
            return false
        }

        let babyDescriptor = FetchDescriptor<Baby>(predicate: #Predicate { $0.id == babyID })
        guard let baby = try? modelContext.fetch(babyDescriptor).first else {
            return false
        }

        let remoteUpdatedAt = (record[EventField.updatedAt] as? Date) ?? record.modificationDate ?? Date()
        let encodedFields = encodeSystemFields(of: record)
        let metadata: [String: String]
        if let jsonString = record[EventField.metadataJSON] as? String,
           let data = jsonString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            metadata = decoded
        } else {
            metadata = [:]
        }

        let descriptor = FetchDescriptor<TrackingEvent>(predicate: #Predicate { $0.id == eventID })
        if let existing = try? modelContext.fetch(descriptor).first {
            if existing.needsCloudSync && existing.updatedAt > remoteUpdatedAt {
                return false
            }
            existing.type = type
            existing.startTime = startTime
            existing.endTime = record[EventField.endTime] as? Date
            existing.notes = record[EventField.notes] as? String
            existing.metadata = metadata
            existing.pausedAt = record[EventField.pausedAt] as? Date
            existing.totalPausedDuration = (record[EventField.totalPausedDuration] as? Double) ?? 0
            existing.baby = baby
            existing.cloudSystemFields = encodedFields
            existing.updatedAt = remoteUpdatedAt
            existing.needsCloudSync = false
            return true
        }

        let event = TrackingEvent(
            id: eventID,
            type: type,
            startTime: startTime,
            endTime: record[EventField.endTime] as? Date,
            notes: record[EventField.notes] as? String,
            metadata: metadata,
            pausedAt: record[EventField.pausedAt] as? Date,
            totalPausedDuration: (record[EventField.totalPausedDuration] as? Double) ?? 0,
            baby: baby,
            cloudSystemFields: encodedFields,
            updatedAt: remoteUpdatedAt,
            needsCloudSync: false
        )
        modelContext.insert(event)
        return true
    }

    private func applyRemoteDeletion(recordID: CKRecord.ID, recordType: CKRecord.RecordType) -> Bool {
        if recordType == RecordType.trackingEvent,
           recordID.recordName.hasPrefix("event-"),
           let uuid = UUID(uuidString: String(recordID.recordName.dropFirst("event-".count))) {
            let descriptor = FetchDescriptor<TrackingEvent>(predicate: #Predicate { $0.id == uuid })
            if let event = try? modelContext.fetch(descriptor).first {
                modelContext.delete(event)
                return true
            }
        } else if recordType == RecordType.baby,
                  recordID.recordName.hasPrefix("baby-"),
                  let uuid = UUID(uuidString: String(recordID.recordName.dropFirst("baby-".count))) {
            let descriptor = FetchDescriptor<Baby>(predicate: #Predicate { $0.id == uuid })
            if let baby = try? modelContext.fetch(descriptor).first {
                modelContext.delete(baby)
                return true
            }
        }
        return false
    }

    private func removeLocalBaby(for zoneID: CKRecordZone.ID) -> Bool {
        let babies = (try? modelContext.fetch(FetchDescriptor<Baby>())) ?? []
        guard let match = babies.first(where: { $0.resolvedCloudZoneName == zoneID.zoneName }) else {
            return false
        }
        modelContext.delete(match)
        return true
    }

    private func removeUntouchedPlaceholderBabiesIfNeeded() {
        let babies = (try? modelContext.fetch(FetchDescriptor<Baby>())) ?? []
        if babies.count == 1, let onlyBaby = babies.first, onlyBaby.isUntouchedPlaceholder {
            modelContext.delete(onlyBaby)
        }
    }

    /// If two caregivers start sleep simultaneously before syncing, keep the earliest startTime
    /// and remove duplicate active sleep sessions for the same baby.
    private func reconcileDuplicateActiveSleeps() {
        let babies = (try? modelContext.fetch(FetchDescriptor<Baby>())) ?? []
        for baby in babies {
            let activeSleeps = (baby.events ?? [])
                .filter { $0.type == .sleep && $0.endTime == nil }
                .sorted { $0.startTime < $1.startTime }
            guard activeSleeps.count > 1 else { continue }
            for duplicate in activeSleeps.dropFirst() {
                CloudSyncChangeQueue.enqueue(
                    CloudSyncPendingDeletion(
                        kind: .eventRecord,
                        recordName: duplicate.cloudRecordName,
                        zoneName: baby.resolvedCloudZoneName,
                        zoneOwnerName: baby.cloudZoneOwnerName,
                        isOwnedByCurrentUser: baby.isOwnedByCurrentUser
                    )
                )
                modelContext.delete(duplicate)
            }
        }
    }

    private func markLocalRecordSynced(_ record: CKRecord) -> Bool {
        let encodedFields = encodeSystemFields(of: record)
        if record.recordType == RecordType.baby,
           let idString = record[BabyField.babyID] as? String,
           let uuid = UUID(uuidString: idString) {
            let descriptor = FetchDescriptor<Baby>(predicate: #Predicate { $0.id == uuid })
            if let baby = try? modelContext.fetch(descriptor).first {
                baby.cloudSystemFields = encodedFields
                let savedUpdatedAt = record[BabyField.updatedAt] as? Date
                if savedUpdatedAt == nil || baby.updatedAt <= savedUpdatedAt!.addingTimeInterval(0.001) {
                    baby.needsCloudSync = false
                }
                return true
            }
        } else if record.recordType == RecordType.trackingEvent,
                  let idString = record[EventField.eventID] as? String,
                  let uuid = UUID(uuidString: idString) {
            let descriptor = FetchDescriptor<TrackingEvent>(predicate: #Predicate { $0.id == uuid })
            if let event = try? modelContext.fetch(descriptor).first {
                event.cloudSystemFields = encodedFields
                let savedUpdatedAt = record[EventField.updatedAt] as? Date
                if savedUpdatedAt == nil || event.updatedAt <= savedUpdatedAt!.addingTimeInterval(0.001) {
                    event.needsCloudSync = false
                }
                return true
            }
        }
        return false
    }

    // MARK: - Helpers

    private func encodeSystemFields(of record: CKRecord) -> Data {
        let archiver = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: archiver)
        archiver.finishEncoding()
        return archiver.encodedData
    }

    private func makeRecord(type: String, recordID: CKRecord.ID, systemFields: Data?) -> CKRecord {
        if let systemFields,
           let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: systemFields) {
            unarchiver.requiresSecureCoding = true
            let decoded = CKRecord(coder: unarchiver)
            unarchiver.finishDecoding()
            if let decoded, decoded.recordID == recordID {
                return decoded
            }
        }
        return CKRecord(recordType: type, recordID: recordID)
    }

    private func loadEngineState(forKey key: String) -> CKSyncEngine.State.Serialization? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: data)
    }

    private func saveEngineState(_ state: CKSyncEngine.State.Serialization, forKey key: String) {
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func clearPendingLeaveDeletion(for zoneID: CKRecordZone.ID) {
        let matching = CloudSyncChangeQueue.loadAll().filter {
            $0.kind == .leaveSharedBabyZone && $0.zoneName == zoneID.zoneName
        }
        if !matching.isEmpty {
            CloudSyncChangeQueue.remove(Set(matching))
        }
    }

    /// Resolves a `.serverRecordChanged` save failure without getting stuck in a stale change-tag loop:
    /// if local edits are newer, adopts the server record's system fields (latest `recordChangeTag`) and
    /// re-enqueues the save; otherwise applies the newer remote record locally.
    private func resolveServerRecordConflict(
        _ serverRecord: CKRecord,
        scope: CKDatabase.Scope,
        syncEngine: CKSyncEngine
    ) -> (didMutate: Bool, didApplyRemote: Bool) {
        let encodedFields = encodeSystemFields(of: serverRecord)

        if serverRecord.recordType == RecordType.baby,
           let idString = serverRecord[BabyField.babyID] as? String,
           let babyID = UUID(uuidString: idString) {
            let remoteUpdatedAt = (serverRecord[BabyField.updatedAt] as? Date) ?? serverRecord.modificationDate ?? .distantPast
            let descriptor = FetchDescriptor<Baby>(predicate: #Predicate { $0.id == babyID })
            if let existing = try? modelContext.fetch(descriptor).first,
               existing.needsCloudSync && existing.updatedAt > remoteUpdatedAt {
                existing.cloudSystemFields = encodedFields
                syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(serverRecord.recordID)])
                return (true, false)
            }
        } else if serverRecord.recordType == RecordType.trackingEvent,
                  let idString = serverRecord[EventField.eventID] as? String,
                  let eventID = UUID(uuidString: idString) {
            let remoteUpdatedAt = (serverRecord[EventField.updatedAt] as? Date) ?? serverRecord.modificationDate ?? .distantPast
            let descriptor = FetchDescriptor<TrackingEvent>(predicate: #Predicate { $0.id == eventID })
            if let existing = try? modelContext.fetch(descriptor).first,
               existing.needsCloudSync && existing.updatedAt > remoteUpdatedAt {
                existing.cloudSystemFields = encodedFields
                syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(serverRecord.recordID)])
                return (true, false)
            }
        }

        let applied = applyRemoteRecord(serverRecord, scope: scope)
        return (applied, applied)
    }

    private func clearLocalSystemFields(for recordID: CKRecord.ID) -> Bool {
        if recordID.recordName.hasPrefix("baby-"),
           let uuid = UUID(uuidString: String(recordID.recordName.dropFirst("baby-".count))) {
            let descriptor = FetchDescriptor<Baby>(predicate: #Predicate { $0.id == uuid })
            if let baby = try? modelContext.fetch(descriptor).first, baby.cloudSystemFields != nil {
                baby.cloudSystemFields = nil
                return true
            }
        } else if recordID.recordName.hasPrefix("event-"),
                  let uuid = UUID(uuidString: String(recordID.recordName.dropFirst("event-".count))) {
            let descriptor = FetchDescriptor<TrackingEvent>(predicate: #Predicate { $0.id == uuid })
            if let event = try? modelContext.fetch(descriptor).first, event.cloudSystemFields != nil {
                event.cloudSystemFields = nil
                return true
            }
        }
        return false
    }

    private func reloadSystemExtensions() {
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        let context = modelContext
        Task {
            await reconcileLiveActivities()
            await SleepNotificationManager.shared.rescheduleAll(in: context)
        }
    }

    /// Ends any local Sleep or Pump Live Activities whose underlying event was stopped or deleted remotely.
    private func reconcileLiveActivities() async {
        let activeDescriptor = FetchDescriptor<TrackingEvent>(
            predicate: #Predicate { $0.endTime == nil }
        )
        let activeEvents = (try? modelContext.fetch(activeDescriptor)) ?? []
        let activeSleepIDs = Set(activeEvents.filter { $0.type == .sleep }.map(\.id))
        let activePumpIDs = Set(activeEvents.filter { $0.type == .pump }.map(\.id))

        for activity in Activity<SleepActivityAttributes>.activities {
            if !activeSleepIDs.contains(activity.attributes.eventID) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        for activity in Activity<PumpActivityAttributes>.activities {
            if !activePumpIDs.contains(activity.attributes.eventID) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}

/// Non-isolated `CKSyncEngineDelegate` bridge that forwards sync engine callbacks onto `CloudKitSyncManager`.
private final class SyncEngineDelegateBridge: NSObject, CKSyncEngineDelegate, @unchecked Sendable {
    let scope: CKDatabase.Scope
    weak var manager: CloudKitSyncManager?

    init(scope: CKDatabase.Scope, manager: CloudKitSyncManager) {
        self.scope = scope
        self.manager = manager
    }

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        await manager?.handleEngineEvent(event, scope: scope, syncEngine: syncEngine)
    }

    func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        await manager?.nextRecordZoneChangeBatch(context, scope: scope, syncEngine: syncEngine)
    }
}
