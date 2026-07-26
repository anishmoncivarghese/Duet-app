// Duet/Duet/Duet/Features/Journal/Services/LiveJournalGateway.swift
import CloudKit
import Foundation

final class LiveJournalGateway: JournalGateway, @unchecked Sendable {
    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID

    init(container: CKContainer, zoneID: CKRecordZone.ID, iAmInviter: Bool) {
        self.database = iAmInviter ? container.privateCloudDatabase : container.sharedCloudDatabase
        self.zoneID = zoneID
    }

    private func shareRoot() -> CKRecord.Reference {
        let rootID = CKRecord.ID(recordName: PairingConstants.pairingShareRootRecordName, zoneID: zoneID)
        return CKRecord.Reference(recordID: rootID, action: .none)
    }

    // MARK: - saveEntry

    func saveEntry(_ env: JournalEntryEnvelope) async throws {
        let recordID = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record: CKRecord
        if let existing = try? await database.record(for: recordID) {
            record = existing
        } else {
            record = CKRecord(recordType: "CD_JournalEntry", recordID: recordID)
        }
        record["id"]             = env.id.uuidString as NSString
        record["authorUserID"]   = env.authorUserID as NSString
        record["authorName"]     = env.authorName as NSString
        record["entryDate"]      = env.entryDate as NSDate
        record["createdAt"]      = env.createdAt as NSDate
        record["lastEditedAt"]   = env.lastEditedAt as NSDate
        record["lastAppendedAt"] = env.lastAppendedAt as NSDate
        record["moodRaw"]        = env.moodRaw as NSString
        record["bodyCiphertext"] = env.bodyCiphertext as NSData
        record["bodyNonce"]      = env.bodyNonce as NSData
        record.parent = shareRoot()
        _ = try await database.save(record)
    }

    // MARK: - deleteEntry

    func deleteEntry(id: UUID) async throws {
        _ = try await database.deleteRecord(withID: CKRecord.ID(recordName: id.uuidString, zoneID: zoneID))
    }

    // MARK: - fetchChanges

    func fetchChanges(since: Data?) async throws -> JournalChangesResult {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var upserted: [JournalEntryEnvelope] = []
            var deletedIDs: [UUID] = []

            let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration(
                previousServerChangeToken: token, resultsLimit: nil, desiredKeys: nil
            )
            let op = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [zoneID],
                configurationsByRecordZoneID: [zoneID: config]
            )
            op.recordWasChangedBlock = { _, result in
                guard case .success(let record) = result,
                      record.recordType == "CD_JournalEntry",
                      let env = Self.envelope(from: record) else { return }
                upserted.append(env)
            }
            op.recordWithIDWasDeletedBlock = { recordID, recordType in
                guard recordType == "CD_JournalEntry",
                      let id = UUID(uuidString: recordID.recordName) else { return }
                deletedIDs.append(id)
            }
            op.recordZoneFetchResultBlock = { _, result in
                switch result {
                case .success(let outcome):
                    let newToken = try? NSKeyedArchiver.archivedData(
                        withRootObject: outcome.serverChangeToken,
                        requiringSecureCoding: true
                    )
                    cont.resume(returning: JournalChangesResult(
                        upserted: upserted, deletedIDs: deletedIDs, newToken: newToken
                    ))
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
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: "journal.zone.v1")
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        info.shouldSendMutableContent = false
        sub.notificationInfo = info
        do {
            _ = try await database.save(sub)
        } catch let ck as CKError
            where ck.code == .serverRejectedRequest || ck.code == .permissionFailure {
            // Already exists — not an error
        }
    }

    // MARK: - Record parsing

    private static func envelope(from record: CKRecord) -> JournalEntryEnvelope? {
        guard
            let idStr      = record["id"] as? String,
            let id         = UUID(uuidString: idStr),
            let authorUID  = record["authorUserID"] as? String,
            let authorName = record["authorName"] as? String,
            let entryDate  = record["entryDate"] as? Date,
            let createdAt  = record["createdAt"] as? Date,
            let lastEdited = record["lastEditedAt"] as? Date,
            let lastAppend = record["lastAppendedAt"] as? Date,
            let moodRaw    = record["moodRaw"] as? String,
            let ciphertext = record["bodyCiphertext"] as? Data,
            let nonce      = record["bodyNonce"] as? Data
        else { return nil }
        return JournalEntryEnvelope(
            id: id, authorUserID: authorUID, authorName: authorName,
            entryDate: entryDate, createdAt: createdAt,
            lastEditedAt: lastEdited, lastAppendedAt: lastAppend,
            moodRaw: moodRaw, bodyCiphertext: ciphertext, bodyNonce: nonce
        )
    }
}
