// Duet/Duet/Features/Rules/Services/LiveRulesGateway.swift
import CloudKit
import Foundation

final class LiveRulesGateway: RulesGateway, @unchecked Sendable {
    private let container: CKContainer
    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID

    init(container: CKContainer, zoneID: CKRecordZone.ID, iAmInviter: Bool) {
        self.container = container
        self.database = iAmInviter ? container.privateCloudDatabase : container.sharedCloudDatabase
        self.zoneID = zoneID
    }

    // Share-hierarchy parent so acceptors can create records in the shared zone.
    private var shareRootRef: CKRecord.Reference {
        let rootID = CKRecord.ID(
            recordName: PairingConstants.pairingShareRootRecordName,
            zoneID: zoneID
        )
        return CKRecord.Reference(recordID: rootID, action: .none)
    }

    private func addToShareHierarchy(_ record: CKRecord) {
        record.parent = shareRootRef
    }

    // MARK: — Save

    func saveRule(_ env: RuleEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: "CD_Rule", recordID: id)
        record["id"] = env.id.uuidString as NSString
        record["tagRaw"] = env.tagRaw as NSString
        record["createdAt"] = env.createdAt as NSDate
        record["createdByUserRecordName"] = env.createdByUserRecordName as NSString
        if let d = env.deletedAt { record["deletedAt"] = d as NSDate }
        addToShareHierarchy(record)
        try await save(record)
    }

    /// Fetches the record for `id`, or `nil` ONLY when it genuinely doesn't exist.
    /// Any other error (network/throttle) propagates — we must NOT fall back to a
    /// fresh record for a record that actually exists, or CloudKit rejects the save
    /// with "record to insert already exists".
    private func existingRecord(for id: CKRecord.ID) async throws -> CKRecord? {
        do {
            return try await database.record(for: id)
        } catch let ck as CKError where ck.code == .unknownItem {
            return nil
        }
    }

    func saveVersion(_ env: RuleVersionEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        // Fetch existing record to get the server change tag for optimistic concurrency.
        let record: CKRecord
        if let existing = try await existingRecord(for: id) {
            record = existing
        } else {
            record = CKRecord(recordType: "CD_RuleVersion", recordID: id)
        }
        populateVersionRecord(record, from: env)
        addToShareHierarchy(record)

        // Use ifServerRecordUnchanged only when we have an etag to compare against.
        let policy: CKModifyRecordsOperation.RecordSavePolicy = env.etag != nil
            ? .ifServerRecordUnchanged
            : .changedKeys

        do {
            _ = try await database.modifyRecords(
                saving: [record], deleting: [],
                savePolicy: policy, atomically: true
            )
        } catch let ck as CKError where ck.code == .serverRecordChanged {
            // Fetch the latest server version and surface it for UI conflict resolution.
            let serverRecord = ck.serverRecord
            let latest = serverRecord.flatMap { Self.version(from: $0) }
            throw RulesGatewayError.serverRecordChanged(latestVersion: latest)
        } catch let ck as CKError {
            throw RulesGatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func saveVersionsAtomically(_ envs: [RuleVersionEnvelope]) async throws {
        var records: [CKRecord] = []
        for env in envs {
            let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
            let record: CKRecord
            if let existing = try await existingRecord(for: id) {
                record = existing
            } else {
                record = CKRecord(recordType: "CD_RuleVersion", recordID: id)
            }
            populateVersionRecord(record, from: env)
            addToShareHierarchy(record)
            records.append(record)
        }
        do {
            _ = try await database.modifyRecords(
                saving: records, deleting: [],
                savePolicy: .changedKeys, atomically: true
            )
        } catch let ck as CKError {
            throw RulesGatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func deleteRule(id: UUID) async throws {
        let recordID = CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
        do {
            try await database.deleteRecord(withID: recordID)
        } catch let ck as CKError where ck.code == .unknownItem { }
        catch let ck as CKError {
            throw RulesGatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    // MARK: — Fetch

    func fetchVersion(id: UUID) async throws -> RuleVersionEnvelope? {
        let recordID = CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
        guard let record = try? await database.record(for: recordID) else { return nil }
        return Self.version(from: record)
    }

    func fetchChanges(since: Data?) async throws -> RulesZoneChanges {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var rules: [RuleEnvelope] = []
            var versions: [RuleVersionEnvelope] = []
            let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration(
                previousServerChangeToken: token, resultsLimit: nil, desiredKeys: nil
            )
            let op = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [zoneID],
                configurationsByRecordZoneID: [zoneID: config]
            )
            op.recordWasChangedBlock = { _, result in
                guard case .success(let record) = result else { return }
                switch record.recordType {
                case "CD_Rule":    if let r = Self.rule(from: record) { rules.append(r) }
                case "CD_RuleVersion": if let v = Self.version(from: record) { versions.append(v) }
                default: break
                }
            }
            op.recordZoneFetchResultBlock = { _, result in
                switch result {
                case .success(let outcome):
                    let newToken = (try? NSKeyedArchiver.archivedData(
                        withRootObject: outcome.serverChangeToken,
                        requiringSecureCoding: true
                    ))
                    cont.resume(returning: RulesZoneChanges(rules: rules, versions: versions, newToken: newToken))
                case .failure(let e):
                    cont.resume(throwing: e)
                }
            }
            op.fetchRecordZoneChangesResultBlock = { _ in }
            database.add(op)
        }
    }

    // MARK: — Subscription

    func ensureVersionSubscription() async throws {
        let subID = "rules.version.v1"
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: subID)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        info.shouldSendMutableContent = false   // Rules notifications skip NSE
        sub.notificationInfo = info
        do {
            _ = try await database.save(sub)
        } catch let ck as CKError where ck.code == .serverRejectedRequest || ck.code == .permissionFailure {
            // Already exists or permissions issue — not fatal.
        } catch let ck as CKError {
            throw RulesGatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    // MARK: — Record helpers

    private func save(_ record: CKRecord) async throws {
        do { _ = try await database.save(record) }
        catch let ck as CKError {
            throw RulesGatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    private func populateVersionRecord(_ record: CKRecord, from env: RuleVersionEnvelope) {
        record["id"] = env.id.uuidString as NSString
        record["ruleID"] = env.ruleID.uuidString as NSString
        record["ruleTagRaw"] = env.ruleTagRaw as NSString
        record["stateRaw"] = env.stateRaw as NSString
        record["ciphertext"] = env.ciphertext as NSData
        record["nonce"] = env.nonce as NSData
        if let ct = env.rejectionReasonCiphertext { record["rejectionReasonCiphertext"] = ct as NSData }
        if let n = env.rejectionReasonNonce { record["rejectionReasonNonce"] = n as NSData }
        record["proposedAt"] = env.proposedAt as NSDate
        record["proposedByUserRecordName"] = env.proposedByUserRecordName as NSString
        record["proposedByDisplayName"] = env.proposedByDisplayName as NSString
        if let d = env.decidedAt { record["decidedAt"] = d as NSDate }
        if let s = env.decidedByUserRecordName { record["decidedByUserRecordName"] = s as NSString }
        if let s = env.decidedByDisplayName { record["decidedByDisplayName"] = s as NSString }
        if let u = env.counteredByVersionID { record["counteredByVersionID"] = u.uuidString as NSString }
        if let u = env.supersededByVersionID { record["supersededByVersionID"] = u.uuidString as NSString }
        record["isDeletionRequest"] = NSNumber(value: env.isDeletionRequest)
    }

    private static func rule(from r: CKRecord) -> RuleEnvelope? {
        guard let id = (r["id"] as? String).flatMap(UUID.init),
              let tagRaw = r["tagRaw"] as? String,
              let createdAt = r["createdAt"] as? Date,
              let createdBy = r["createdByUserRecordName"] as? String else { return nil }
        return RuleEnvelope(
            id: id, tagRaw: tagRaw, createdAt: createdAt,
            createdByUserRecordName: createdBy,
            deletedAt: r["deletedAt"] as? Date
        )
    }

    private static func version(from r: CKRecord) -> RuleVersionEnvelope? {
        guard let id = (r["id"] as? String).flatMap(UUID.init),
              let ruleID = (r["ruleID"] as? String).flatMap(UUID.init),
              let ruleTagRaw = r["ruleTagRaw"] as? String,
              let stateRaw = r["stateRaw"] as? String,
              let ct = r["ciphertext"] as? Data,
              let nonce = r["nonce"] as? Data,
              let proposedAt = r["proposedAt"] as? Date else { return nil }
        return RuleVersionEnvelope(
            id: id, ruleID: ruleID, ruleTagRaw: ruleTagRaw,
            stateRaw: stateRaw, ciphertext: ct, nonce: nonce,
            rejectionReasonCiphertext: r["rejectionReasonCiphertext"] as? Data,
            rejectionReasonNonce: r["rejectionReasonNonce"] as? Data,
            proposedAt: proposedAt,
            proposedByUserRecordName: (r["proposedByUserRecordName"] as? String) ?? "",
            proposedByDisplayName: (r["proposedByDisplayName"] as? String) ?? "",
            decidedAt: r["decidedAt"] as? Date,
            decidedByUserRecordName: r["decidedByUserRecordName"] as? String,
            decidedByDisplayName: r["decidedByDisplayName"] as? String,
            counteredByVersionID: (r["counteredByVersionID"] as? String).flatMap(UUID.init),
            supersededByVersionID: (r["supersededByVersionID"] as? String).flatMap(UUID.init),
            isDeletionRequest: (r["isDeletionRequest"] as? NSNumber)?.boolValue ?? false,
            etag: r.recordChangeTag
        )
    }
}
