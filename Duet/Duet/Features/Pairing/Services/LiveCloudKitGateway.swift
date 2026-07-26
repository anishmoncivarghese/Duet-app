import CloudKit
import Foundation
import OSLog

final class LiveCloudKitGateway: CloudKitGateway, @unchecked Sendable {
    private let container: CKContainer
    private let privateDB: CKDatabase
    private let sharedDB: CKDatabase
    private let publicDB: CKDatabase
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "pairing.gateway")

    init(containerIdentifier: String = "iCloud.com.anishvarghese.Duet") {
        self.container = CKContainer(identifier: containerIdentifier)
        self.privateDB = container.privateCloudDatabase
        self.sharedDB = container.sharedCloudDatabase
        self.publicDB = container.publicCloudDatabase
    }

    func accountStatus() async throws -> CKAccountStatus {
        try await container.accountStatus()
    }

    func purgeAllCloudKitData() async {
        // Deleted in SEPARATE calls so a missing zone (e.g. the acceptor has no "Duet"
        // zone in their private DB) doesn't prevent the other from being deleted.
        // - com.apple.coredata.cloudkit.zone: the .automatic SwiftData mirror — holds the
        //   CD_Partnership copy that resurrects a stale pairing on reinstall.
        // - "Duet": the custom shared pairing/messaging zone (share, root, messages, rules).
        for zoneName in ["com.apple.coredata.cloudkit.zone", PairingConstants.sharedZoneName] {
            let zoneID = CKRecordZone.ID(zoneName: zoneName)
            _ = try? await privateDB.modifyRecordZones(saving: [], deleting: [zoneID])
        }
    }

    func ensureSharedZone() async throws -> CKRecordZone.ID {
        let id = CKRecordZone.ID(zoneName: PairingConstants.sharedZoneName)
        let zone = CKRecordZone(zoneID: id)
        do {
            _ = try await privateDB.modifyRecordZones(saving: [zone], deleting: [])
        } catch let ck as CKError where ck.code == .serverRecordChanged {
            // Already exists
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
        return id
    }

    func createShare(rootRecordID: CKRecord.ID) async throws -> (share: CKShare, shareURL: URL) {
        logger.info("createShare start: container=\(self.container.containerIdentifier ?? "nil", privacy: .public) zone=\(rootRecordID.zoneID.zoneName, privacy: .public) root=\(rootRecordID.recordName, privacy: .public)")
        // Pre-flight adopt: if a share already exists for this root, reuse it instead of
        // fighting CloudKit's residual state from an interrupted previous attempt.
        if let existing = try? await fetchExistingShare(rootRecordID: rootRecordID), let url = existing.url {
            // Earlier builds saved shares with the default `.none` publicPermission, which
            // makes the URL unresolvable for the acceptor. Upgrade on adopt so users who
            // installed those broken builds don't have to manually unpair.
            if existing.publicPermission != .readWrite {
                existing.publicPermission = .readWrite
                do {
                    _ = try await privateDB.modifyRecords(
                        saving: [existing], deleting: [],
                        savePolicy: .changedKeys, atomically: true
                    )
                    logger.info("createShare upgraded adopted share to publicPermission=readWrite")
                } catch let ck as CKError {
                    logger.error("createShare failed to upgrade publicPermission: \(ck.localizedDescription, privacy: .public)")
                    throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
                }
            }
            logger.info("createShare adopted existing share url=\(url.absoluteString, privacy: .public)")
            return (existing, url)
        }

        // 1. Fetch existing root record (if any) so we have its server etag.
        //    Avoids serverRecordChanged on a leftover root from a previous attempt.
        var root: CKRecord
        do {
            root = try await privateDB.record(for: rootRecordID)
        } catch let ck as CKError where ck.code == .unknownItem {
            root = CKRecord(recordType: PairingConstants.pairingShareRecordType, recordID: rootRecordID)
            // Stamp every field on initial creation so CloudKit Development auto-creates
            // them all in the schema in one go. Production requires every field to be
            // pre-deployed, so seeding empty values here makes the schema self-bootstrap
            // during dev runs (the values get overwritten by writeMyDisplayName later).
            root["createdAt"] = Date() as CKRecordValue
            root["partnerADisplayName"] = "" as CKRecordValue
            root["partnerBDisplayName"] = "" as CKRecordValue
            root["partnerAPublicKey"] = Data() as CKRecordValue
            root["partnerBPublicKey"] = Data() as CKRecordValue
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }

        // 2. Try to create a fresh share for this root.
        let share = CKShare(rootRecord: root)
        share[CKShare.SystemFieldKey.title] = "MyDuet partnership" as CKRecordValue
        // CRITICAL: without this, publicPermission defaults to `.none` and the share is
        // invite-only. The QR-scan flow has no pre-added participants, so the acceptor's
        // `shareMetadata(for:)` returns NOT_FOUND and pairing always fails. `.readWrite`
        // makes the share resolvable by anyone with the URL — which is what the QR flow
        // needs (the QR itself is the access token).
        share.publicPermission = .readWrite
        do {
            let (saveResults, _) = try await privateDB.modifyRecords(
                saving: [root, share], deleting: [],
                savePolicy: .changedKeys, atomically: true
            )
            // Iterate saveResults — find any saved CKShare regardless of which recordID Cloud assigned.
            for (_, result) in saveResults {
                if case .success(let saved) = result, let savedShare = saved as? CKShare, let url = savedShare.url {
                    logger.info("createShare success url=\(url.absoluteString, privacy: .public) shareRecordID=\(savedShare.recordID.recordName, privacy: .public)")
                    return (savedShare, url)
                }
            }
            logger.error("createShare modifyRecords succeeded but no CKShare in results")
            throw GatewayError.shareNotFound
        } catch let gwe as GatewayError {
            throw gwe
        } catch let ck as CKError where ck.code == .alreadyShared {
            // Root already has a share — use the existing one.
            if let existing = try await fetchExistingShare(rootRecordID: rootRecordID), let url = existing.url {
                return (existing, url)
            }
            throw GatewayError.wrapped(code: .alreadyShared, description: "share exists but URL unavailable")
        } catch let ck as CKError where ck.code == .referenceViolation {
            // Root exists with a dangling share reference (share was deleted during a
            // previous unpair but the root record was not). Delete the stale root first
            // (throwing — if this fails, surface the error rather than looping on CK31).
            try await deleteRootRecord(rootRecordID: rootRecordID)
            return try await retryAfterServerRecordChanged(rootRecordID: rootRecordID)
        } catch let ck as CKError where ck.code == .serverRecordChanged {
            // Stale etag — usually because cleanup deleted the root and CK has a tombstone.
            // Refetch with current state and retry once with allKeys to overwrite.
            return try await retryAfterServerRecordChanged(rootRecordID: rootRecordID)
        } catch let ck as CKError where ck.code == .partialFailure {
            // Per-record errors. If any sub-error is alreadyShared, adopt; otherwise rethrow.
            if let perItem = ck.partialErrorsByItemID {
                for (_, sub) in perItem {
                    if let cke = sub as? CKError, cke.code == .alreadyShared,
                       let existing = try? await fetchExistingShare(rootRecordID: rootRecordID), let url = existing.url {
                        return (existing, url)
                    }
                }
            }
            throw GatewayError.wrapped(code: .partialFailure, description: ck.localizedDescription)
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    private func retryAfterServerRecordChanged(rootRecordID: CKRecord.ID) async throws -> (share: CKShare, shareURL: URL) {
        // Try to adopt any existing share first.
        if let existing = try? await fetchExistingShare(rootRecordID: rootRecordID), let url = existing.url {
            return (existing, url)
        }
        // Otherwise force-overwrite with a fresh root.
        let root = CKRecord(recordType: PairingConstants.pairingShareRecordType, recordID: rootRecordID)
        root["createdAt"] = Date() as CKRecordValue
        let share = CKShare(rootRecord: root)
        share[CKShare.SystemFieldKey.title] = "MyDuet partnership" as CKRecordValue
        share.publicPermission = .readWrite
        do {
            let (saveResults, _) = try await privateDB.modifyRecords(
                saving: [root, share], deleting: [],
                savePolicy: .allKeys, atomically: true
            )
            for (_, result) in saveResults {
                if case .success(let saved) = result, let savedShare = saved as? CKShare, let url = savedShare.url {
                    return (savedShare, url)
                }
            }
            throw GatewayError.shareNotFound
        } catch let ck as CKError where ck.code == .referenceViolation {
            // The `share` system field persists on the server even after root deletion
            // (CloudKit tombstone retains it). Cannot be cleared by any save operation.
            // Delete the entire zone to wipe all stale system state, then rebuild.
            return try await resetZoneAndCreateShare(rootRecordID: rootRecordID)
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    private func resetZoneAndCreateShare(rootRecordID: CKRecord.ID) async throws -> (share: CKShare, shareURL: URL) {
        logger.warning("resetZoneAndCreateShare: purging zone \(rootRecordID.zoneID.zoneName, privacy: .public)")
        try await purgeZone(zoneID: rootRecordID.zoneID)
        let root = CKRecord(recordType: PairingConstants.pairingShareRecordType, recordID: rootRecordID)
        root["createdAt"] = Date() as CKRecordValue
        root["partnerADisplayName"] = "" as CKRecordValue
        root["partnerBDisplayName"] = "" as CKRecordValue
        root["partnerAPublicKey"] = Data() as CKRecordValue
        root["partnerBPublicKey"] = Data() as CKRecordValue
        let share = CKShare(rootRecord: root)
        share[CKShare.SystemFieldKey.title] = "MyDuet partnership" as CKRecordValue
        share.publicPermission = .readWrite
        do {
            let (saveResults, _) = try await privateDB.modifyRecords(
                saving: [root, share], deleting: [],
                savePolicy: .changedKeys, atomically: true
            )
            for (_, result) in saveResults {
                if case .success(let saved) = result, let savedShare = saved as? CKShare, let url = savedShare.url {
                    logger.info("resetZoneAndCreateShare: success url=\(url.absoluteString, privacy: .public)")
                    return (savedShare, url)
                }
            }
            throw GatewayError.shareNotFound
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func acceptShare(metadata: CKShare.Metadata) async throws -> CKShare {
        do {
            let results = try await container.accept([metadata])
            guard let (_, result) = results.first, case .success(let share) = result else {
                throw GatewayError.shareNotFound
            }
            return share
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func acceptShareByURL(_ shareURL: URL) async throws -> CKShare {
        logger.info("acceptShareByURL start: container=\(self.container.containerIdentifier ?? "nil", privacy: .public) url=\(shareURL.absoluteString, privacy: .public)")
        do {
            // Use this gateway's container, not CKContainer.default(). The default container's
            // identifier is derived from bundle config and isn't guaranteed to match
            // `iCloud.com.anishvarghese.Duet`; mismatches cause shareMetadata to return
            // NOT_FOUND even when the share exists.
            let metadata = try await container.shareMetadata(for: shareURL)
            logger.info("acceptShareByURL fetched metadata: ownerContainer=\(metadata.containerIdentifier, privacy: .public) zone=\(metadata.share.recordID.zoneID.zoneName, privacy: .public)")
            return try await acceptShare(metadata: metadata)
        } catch let gwe as GatewayError {
            logger.error("acceptShareByURL GatewayError: \(String(describing: gwe), privacy: .public)")
            throw gwe
        } catch let ck as CKError {
            logger.error("acceptShareByURL CKError code=\(ck.code.rawValue, privacy: .public) desc=\(ck.localizedDescription, privacy: .public)")
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func fetchExistingShare(rootRecordID: CKRecord.ID) async throws -> CKShare? {
        // Look up the share via the root record's `share` reference instead of querying
        // the `cloudkit.share` system type directly — that type isn't queryable by default
        // and the dashboard query path returns Code=2015 "Type is not marked indexable".
        do {
            let root = try await privateDB.record(for: rootRecordID)
            guard let shareRef = root.share else { return nil }
            let shareRecord = try await privateDB.record(for: shareRef.recordID)
            return shareRecord as? CKShare
        } catch let ck as CKError where ck.code == .unknownItem || ck.code == .zoneNotFound {
            return nil
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func deleteShare(rootRecordID: CKRecord.ID) async throws {
        guard let share = try await fetchExistingShare(rootRecordID: rootRecordID) else { return }
        do {
            _ = try await privateDB.modifyRecords(saving: [], deleting: [share.recordID])
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func deleteRootRecord(rootRecordID: CKRecord.ID) async throws {
        do {
            _ = try await privateDB.deleteRecord(withID: rootRecordID)
        } catch let ck as CKError where ck.code == .unknownItem {
            // Already gone — fine.
        } catch let ck as CKError where ck.code == .referenceViolation {
            // iOS 26 CloudKit refuses to delete a share-root record that still has a
            // `share` system reference (active or stale). Direct record deletion is
            // blocked. Purge the entire zone — this clears all system constraints and
            // leaves a clean zone for createShare to work in.
            logger.warning("deleteRootRecord: referenceViolation — purging zone \(rootRecordID.zoneID.zoneName, privacy: .public)")
            try await purgeZone(zoneID: rootRecordID.zoneID)
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    private func purgeZone(zoneID: CKRecordZone.ID) async throws {
        do {
            _ = try await privateDB.modifyRecordZones(saving: [], deleting: [zoneID])
        } catch let ck as CKError where ck.code == .zoneNotFound || ck.code == .unknownItem {
            // Already gone — fine.
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
        let zone = CKRecordZone(zoneID: zoneID)
        do {
            _ = try await privateDB.modifyRecordZones(saving: [zone], deleting: [])
        } catch let ck as CKError where ck.code == .serverRecordChanged {
            // Zone already recreated.
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
        // Signal MessagingCoordinator to clear stale local thread/message state on next launch.
        UserDefaults.standard.set(true, forKey: "com.duet.messaging.zoneWasPurged")
    }

    func publishManualCode(_ entry: ManualCodeEntry) async throws {
        let record = CKRecord(
            recordType: PairingConstants.manualCodeRecordType,
            recordID: CKRecord.ID(recordName: entry.code)
        )
        record["shareURL"] = entry.shareURL.absoluteString as CKRecordValue
        record["createdAt"] = entry.createdAt as CKRecordValue
        record["expiresAt"] = entry.expiresAt as CKRecordValue
        do {
            _ = try await publicDB.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys, atomically: true)
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func resolveManualCode(_ code: String) async throws -> URL {
        do {
            let record = try await publicDB.record(for: CKRecord.ID(recordName: code))
            guard let urlString = record["shareURL"] as? String,
                  let url = URL(string: urlString) else {
                throw GatewayError.manualCodeNotFound
            }
            if let expires = record["expiresAt"] as? Date, expires < Date() {
                throw GatewayError.manualCodeExpired
            }
            return url
        } catch let ck as CKError where ck.code == .unknownItem {
            throw GatewayError.manualCodeNotFound
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func deleteManualCode(_ code: String) async throws {
        do {
            _ = try await publicDB.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: code)])
        } catch let ck as CKError where ck.code == .unknownItem {
            // Already gone
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    // MARK: - Acceptor handshake (public DB)
    // Uses the EXISTING ManualPairCode record type (already in production schema) to
    // avoid the CloudKit owner-only restriction on the share root record. The acceptor
    // encodes their name + public key as URL query parameters in the shareURL field.
    // Record name prefix "resp-" distinguishes these from actual manual-code records.

    func acceptorHandshakeKey(for shareURL: URL) -> String {
        // Both inviter and acceptor can derive the same 9-char manual code from the share URL.
        let code = ManualCode.derive(from: shareURL).value
        return "resp-\(code)"
    }

    func publishAcceptorHandshake(key: String, name: String, publicKey: Data) async throws {
        // Encode acceptor data as URL query params inside the existing shareURL field.
        let b64Key = publicKey.base64EncodedString()
        guard var comps = URLComponents(string: "duet-acceptor://h") else { return }
        comps.queryItems = [
            URLQueryItem(name: "n", value: name),
            URLQueryItem(name: "k", value: b64Key)
        ]
        guard let encodedURL = comps.url?.absoluteString else { return }

        let record = CKRecord(
            recordType: PairingConstants.manualCodeRecordType,   // existing production type
            recordID: CKRecord.ID(recordName: key)
        )
        record["shareURL"] = encodedURL as CKRecordValue
        record["createdAt"] = Date() as CKRecordValue
        record["expiresAt"] = Date().addingTimeInterval(PairingConstants.manualCodeTTL * 6) as CKRecordValue
        do {
            _ = try await publicDB.modifyRecords(saving: [record], deleting: [], savePolicy: .changedKeys, atomically: true)
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func fetchAcceptorHandshake(key: String) async throws -> (name: String?, publicKey: Data?)? {
        do {
            let record = try await publicDB.record(for: CKRecord.ID(recordName: key))
            guard let urlStr = record["shareURL"] as? String,
                  let comps = URLComponents(string: urlStr),
                  comps.scheme == "duet-acceptor" else { return nil }
            let name = comps.queryItems?.first(where: { $0.name == "n" })?.value
            let b64 = comps.queryItems?.first(where: { $0.name == "k" })?.value
            let publicKey = b64.flatMap { Data(base64Encoded: $0) }
            return (name, publicKey)
        } catch let ck as CKError where ck.code == .unknownItem {
            return nil
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func deleteAcceptorHandshake(key: String) async throws {
        do {
            _ = try await publicDB.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: key)])
        } catch let ck as CKError where ck.code == .unknownItem {
            // Already gone
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func subscribeToZoneChanges(zoneID: CKRecordZone.ID) async throws {
        let subID = "duet-shared-zone-changes"
        let sub = CKDatabaseSubscription(subscriptionID: subID)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        sub.notificationInfo = info
        do {
            _ = try await sharedDB.modifySubscriptions(saving: [sub], deleting: [])
        } catch let ck as CKError where ck.code == .serverRecordChanged {
            // Already exists
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func fetchSharedPartnershipSnapshotAsAcceptor() async throws -> SharedPartnershipSnapshot? {
        // Skips privateDB to avoid returning a stale record from a previous session
        // where this device was the inviter. Goes straight to sharedDB.
        let zoneName = PairingConstants.sharedZoneName
        guard let record = try await fetchFirstSharedPairingShareRoot(zoneName: zoneName) else { return nil }
        // Capture the zone's ownerName — this is the INVITER's iCloud record ID.
        // The acceptor needs it to construct the correct sharedDB zoneID for messaging.
        let ownerName = record.recordID.zoneID.ownerName
        return SharedPartnershipSnapshot(
            partnerADisplayName: record["partnerADisplayName"] as? String,
            partnerBDisplayName: record["partnerBDisplayName"] as? String,
            createdAt: (record["createdAt"] as? Date) ?? Date(),
            partnerAPublicKey: record["partnerAPublicKey"] as? Data,
            partnerBPublicKey: record["partnerBPublicKey"] as? Data,
            zoneOwnerName: ownerName == CKCurrentUserDefaultName ? nil : ownerName
        )
    }

    func fetchSharedPartnershipSnapshot() async throws -> SharedPartnershipSnapshot? {
        // Inviter has the record in privateDB; acceptor has it in sharedDB. Try shared
        // first (acceptor side) then private (inviter side); whichever returns first wins.
        guard let record = try await fetchPairingShareRoot() else { return nil }
        return SharedPartnershipSnapshot(
            partnerADisplayName: record["partnerADisplayName"] as? String,
            partnerBDisplayName: record["partnerBDisplayName"] as? String,
            createdAt: (record["createdAt"] as? Date) ?? Date(),
            partnerAPublicKey: record["partnerAPublicKey"] as? Data,
            partnerBPublicKey: record["partnerBPublicKey"] as? Data
        )
    }

    func writeMyDisplayName(_ name: String, asPartnerA: Bool) async throws {
        try await writeShareRootField(
            asPartnerA ? "partnerADisplayName" : "partnerBDisplayName",
            value: name as CKRecordValue
        )
    }

    func writeMyPublicKey(_ key: Data, asPartnerA: Bool) async throws {
        try await writeShareRootField(
            asPartnerA ? "partnerAPublicKey" : "partnerBPublicKey",
            value: key as CKRecordValue
        )
    }

    private func writeShareRootField(_ field: String, value: CKRecordValue) async throws {
        guard let (record, database) = try await fetchPairingShareRootWithDatabase() else {
            throw GatewayError.shareNotFound
        }
        record[field] = value
        do {
            _ = try await database.modifyRecords(
                saving: [record], deleting: [],
                savePolicy: .changedKeys, atomically: true
            )
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    // MARK: - PairingShare root lookup

    /// Locates the share-root record for the current user. Inviter side: privateDB.
    /// Acceptor side: sharedDB. Tries the fixed recordID first (cheapest); falls back to
    /// enumerating the zone for legacy records. Returns nil if neither database has it.
    private func fetchPairingShareRoot() async throws -> CKRecord? {
        try await fetchPairingShareRootWithDatabase()?.0
    }

    /// Same as `fetchPairingShareRoot` but also returns the database to write back to.
    private func fetchPairingShareRootWithDatabase() async throws -> (CKRecord, CKDatabase)? {
        let zoneID = CKRecordZone.ID(zoneName: PairingConstants.sharedZoneName)
        let recordID = CKRecord.ID(recordName: PairingConstants.pairingShareRootRecordName, zoneID: zoneID)

        // Try privateDB first (inviter's home for the share root).
        // Surface the actual error so we can distinguish "record not in private" from
        // network/auth issues — `try?` swallowed everything before, masking real causes.
        do {
            let record = try await privateDB.record(for: recordID)
            return (record, privateDB)
        } catch let ck as CKError where ck.code == .unknownItem {
            // Expected on the acceptor side (record lives in their sharedDB).
            logger.debug("fetchPairingShareRootWithDatabase: privateDB miss (.unknownItem), trying sharedDB")
        } catch {
            logger.error("fetchPairingShareRootWithDatabase: privateDB lookup error: \(String(describing: error), privacy: .public)")
        }
        // Acceptor's view: enumerate sharedDB. The acceptor's zoneID has the inviter's
        // ownerName (we don't know it ahead of time, so we can't fetch by ID directly).
        if let record = try await fetchFirstSharedPairingShareRoot(zoneName: zoneID.zoneName) {
            return (record, sharedDB)
        }
        logger.error("fetchPairingShareRootWithDatabase: PairingShare root not found in private OR shared DB")
        return nil
    }

    /// Enumerates the shared `Duet` zones and returns the `PairingShare` record from
    /// the most recently created zone. On re-pair, multiple stale "Duet" zones may
    /// exist; picking the latest-`createdAt` one avoids returning a record from a prior
    /// session. Avoids `records(matching:inZoneWith:)` which requires `recordName` to be
    /// marked queryable in the deployed schema — something we can't guarantee for a zone
    /// owned by the inviter.
    private func fetchFirstSharedPairingShareRoot(zoneName: String) async throws -> CKRecord? {
        // Discover all shared zones and filter to the ones with the right name.
        let allZones: [CKRecordZone]
        do {
            allZones = try await sharedDB.allRecordZones()
        } catch let ck as CKError where ck.code == .zoneNotFound || ck.code == .userDeletedZone {
            return nil
        } catch let ck as CKError {
            throw GatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }

        let candidates = allZones.filter { $0.zoneID.zoneName == zoneName }
        guard !candidates.isEmpty else { return nil }

        // If multiple Duet zones exist (re-pair scenario), fetch the PairingShare record
        // from each and pick the one with the most recent `createdAt` to avoid returning
        // a stale record from a prior session.
        var bestRecord: CKRecord?
        var bestDate = Date.distantPast

        for zone in candidates {
            let zoneID = zone.zoneID
            let record: CKRecord? = try? await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CKRecord?, Error>) in
                let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
                let operation = CKFetchRecordZoneChangesOperation(
                    recordZoneIDs: [zoneID],
                    configurationsByRecordZoneID: [zoneID: config]
                )
                var found: CKRecord?
                operation.recordWasChangedBlock = { _, result in
                    if case .success(let r) = result,
                       r.recordType == PairingConstants.pairingShareRecordType {
                        found = r
                    }
                }
                operation.fetchRecordZoneChangesResultBlock = { result in
                    switch result {
                    case .success: continuation.resume(returning: found)
                    case .failure(let error): continuation.resume(throwing: error)
                    }
                }
                sharedDB.add(operation)
            }
            if let r = record {
                let createdAt = (r["createdAt"] as? Date) ?? Date.distantPast
                if createdAt > bestDate {
                    bestRecord = r
                    bestDate = createdAt
                }
            }
        }

        return bestRecord
    }

}
