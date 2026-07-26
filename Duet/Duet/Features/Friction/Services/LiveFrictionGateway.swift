// Duet/Duet/Duet/Features/Friction/Services/LiveFrictionGateway.swift
import CloudKit
import Foundation

final class LiveFrictionGateway: FrictionGateway, @unchecked Sendable {
    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID
    private static let recordType = "CD_Conflict"

    init(container: CKContainer, zoneID: CKRecordZone.ID, iAmInviter: Bool) {
        self.database = iAmInviter ? container.privateCloudDatabase : container.sharedCloudDatabase
        self.zoneID = zoneID
    }

    private func shareRoot() -> CKRecord.Reference {
        let rootID = CKRecord.ID(recordName: PairingConstants.pairingShareRootRecordName, zoneID: zoneID)
        return CKRecord.Reference(recordID: rootID, action: .none)
    }

    // MARK: - saveConflict (with field-scoped merge-and-retry)

    func saveConflict(_ env: ConflictEnvelope, myUserID: String, resolving: Bool) async throws {
        let recordID = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        // First attempt: full write of a fresh or fetched record.
        let record: CKRecord
        if let existing = try? await database.record(for: recordID) {
            record = existing
        } else {
            record = CKRecord(recordType: Self.recordType, recordID: recordID)
        }
        apply(env, to: record)
        record.parent = shareRoot()

        var toSave = record
        var attempt = 0
        while true {
            do {
                _ = try await database.save(toSave)
                return
            } catch let ck as CKError where ck.code == .serverRecordChanged && attempt < 3 {
                attempt += 1
                // Re-fetch the authoritative server copy and re-apply ONLY the fields
                // this device owns, leaving the partner's slot intact. Never call the
                // full `apply` again — that would clobber the partner's perspective.
                guard let server = try? await database.record(for: recordID) else { continue }
                reapplyOwnedFields(env, to: server, myUserID: myUserID, resolving: resolving)
                server.parent = shareRoot()
                toSave = server
            }
        }
    }

    func deleteConflict(id: UUID) async throws {
        _ = try await database.deleteRecord(withID: CKRecord.ID(recordName: id.uuidString, zoneID: zoneID))
    }

    // MARK: - Field application

    private func apply(_ env: ConflictEnvelope, to r: CKRecord) {
        r["id"] = env.id.uuidString as NSString
        r["createdAt"] = env.createdAt as NSDate
        r["occurredOn"] = env.occurredOn as NSDate
        r["title"] = env.title as NSString
        r["topicRaw"] = env.topicRaw as NSString
        r["severityRaw"] = env.severityRaw as NSString
        r["triggerRaw"] = env.triggerRaw as NSString?
        r["statusRaw"] = env.statusRaw as NSString
        r["resolvedAt"] = env.resolvedAt as NSDate?
        r["resolvedByID"] = env.resolvedByID as NSString?
        r["p1AuthorID"] = env.p1AuthorID as NSString
        r["p1Text"] = env.p1Text as NSString
        r["p1MoodRaw"] = env.p1MoodRaw as NSString?
        r["p2AuthorID"] = env.p2AuthorID as NSString?
        r["p2Text"] = env.p2Text as NSString?
        r["p2MoodRaw"] = env.p2MoodRaw as NSString?
    }

    /// On a contended save, write back ONLY the fields this device legitimately owns,
    /// leaving the partner's fields as the server has them.
    private func reapplyOwnedFields(_ env: ConflictEnvelope, to r: CKRecord, myUserID: String, resolving: Bool) {
        if env.p1AuthorID == myUserID {
            // I'm the initiator: I own slot 1 and the shared metadata.
            r["title"] = env.title as NSString
            r["topicRaw"] = env.topicRaw as NSString
            r["severityRaw"] = env.severityRaw as NSString
            r["triggerRaw"] = env.triggerRaw as NSString?
            r["occurredOn"] = env.occurredOn as NSDate
            r["p1AuthorID"] = env.p1AuthorID as NSString
            r["p1Text"] = env.p1Text as NSString
            r["p1MoodRaw"] = env.p1MoodRaw as NSString?
        } else if env.p2AuthorID == myUserID {
            // I'm the partner: I own only slot 2.
            r["p2AuthorID"] = (env.p2AuthorID ?? "") as NSString
            r["p2Text"] = env.p2Text as NSString?
            r["p2MoodRaw"] = env.p2MoodRaw as NSString?
        }
        if resolving {
            r["statusRaw"] = env.statusRaw as NSString
            r["resolvedAt"] = env.resolvedAt as NSDate?
            r["resolvedByID"] = env.resolvedByID as NSString?
        }
    }

    // MARK: - fetchChanges

    func fetchChanges(since: Data?) async throws -> ConflictChangesResult {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var upserted: [ConflictEnvelope] = []
            var deletedIDs: [UUID] = []
            let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration(
                previousServerChangeToken: token, resultsLimit: nil, desiredKeys: nil)
            let op = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [zoneID], configurationsByRecordZoneID: [zoneID: config])
            op.recordWasChangedBlock = { _, result in
                guard case .success(let record) = result,
                      record.recordType == Self.recordType,
                      let env = Self.envelope(from: record) else { return }
                upserted.append(env)
            }
            op.recordWithIDWasDeletedBlock = { recordID, recordType in
                guard recordType == Self.recordType, let id = UUID(uuidString: recordID.recordName) else { return }
                deletedIDs.append(id)
            }
            op.recordZoneFetchResultBlock = { _, result in
                switch result {
                case .success(let outcome):
                    let newToken = try? NSKeyedArchiver.archivedData(
                        withRootObject: outcome.serverChangeToken, requiringSecureCoding: true)
                    cont.resume(returning: ConflictChangesResult(upserted: upserted, deletedIDs: deletedIDs, newToken: newToken))
                case .failure(let e):
                    cont.resume(throwing: e)
                }
            }
            op.fetchRecordZoneChangesResultBlock = { _ in }
            database.add(op)
        }
    }

    // MARK: - ensureSubscription

    func ensureSubscription() async throws {
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: "friction.zone.v1")
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        info.shouldSendMutableContent = false
        sub.notificationInfo = info
        do { _ = try await database.save(sub) }
        catch let ck as CKError where ck.code == .serverRejectedRequest || ck.code == .permissionFailure { }
    }

    // MARK: - Parsing

    private static func envelope(from r: CKRecord) -> ConflictEnvelope? {
        guard
            let idStr = r["id"] as? String, let id = UUID(uuidString: idStr),
            let createdAt = r["createdAt"] as? Date, let occurredOn = r["occurredOn"] as? Date,
            let title = r["title"] as? String,
            let topicRaw = r["topicRaw"] as? String, let severityRaw = r["severityRaw"] as? String,
            let statusRaw = r["statusRaw"] as? String,
            let p1AuthorID = r["p1AuthorID"] as? String, let p1Text = r["p1Text"] as? String
        else { return nil }
        return ConflictEnvelope(
            id: id, createdAt: createdAt, occurredOn: occurredOn, title: title,
            topicRaw: topicRaw, severityRaw: severityRaw, triggerRaw: r["triggerRaw"] as? String,
            statusRaw: statusRaw, resolvedAt: r["resolvedAt"] as? Date, resolvedByID: r["resolvedByID"] as? String,
            p1AuthorID: p1AuthorID, p1Text: p1Text, p1MoodRaw: r["p1MoodRaw"] as? String,
            p2AuthorID: r["p2AuthorID"] as? String, p2Text: r["p2Text"] as? String, p2MoodRaw: r["p2MoodRaw"] as? String)
    }
}
