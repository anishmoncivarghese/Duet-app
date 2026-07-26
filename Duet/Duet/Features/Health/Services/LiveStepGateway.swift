// Duet/Duet/Duet/Features/Health/Services/LiveStepGateway.swift
import CloudKit
import Foundation

final class LiveStepGateway: StepGateway, @unchecked Sendable {
    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID

    init(container: CKContainer, zoneID: CKRecordZone.ID, iAmInviter: Bool) {
        self.database = iAmInviter ? container.privateCloudDatabase : container.sharedCloudDatabase
        self.zoneID = zoneID
    }

    private func shareRoot() -> CKRecord.Reference {
        let rootID = CKRecord.ID(
            recordName: PairingConstants.pairingShareRootRecordName,
            zoneID: zoneID
        )
        return CKRecord.Reference(recordID: rootID, action: .none)
    }

    // MARK: - saveEntry

    func saveEntry(_ env: StepEntryEnvelope) async throws {
        let recordID = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record: CKRecord
        if let existing = try? await database.record(for: recordID) {
            record = existing
        } else {
            record = CKRecord(recordType: "CD_StepEntry", recordID: recordID)
        }
        record["id"]             = env.id.uuidString as NSString
        record["ownerUserID"]    = env.ownerUserID as NSString
        record["date"]           = env.date as NSDate
        record["stepCount"]      = env.stepCount as NSNumber
        record["stepGoal"]       = env.stepGoal as NSNumber
        record["pointsAwarded"]  = NSNumber(value: env.pointsAwarded ? 1 : 0)
        record["updatedAt"]      = env.updatedAt as NSDate
        record["createdAt"]      = env.createdAt as NSDate
        record.parent = shareRoot()
        _ = try await database.save(record)
    }

    // MARK: - fetchChanges

    func fetchChanges(since: Data?) async throws -> StepChangesResult {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var upserted: [StepEntryEnvelope] = []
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
                      record.recordType == "CD_StepEntry",
                      let env = Self.envelope(from: record) else { return }
                upserted.append(env)
            }
            op.recordWithIDWasDeletedBlock = { recordID, recordType in
                guard recordType == "CD_StepEntry",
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
                    cont.resume(returning: StepChangesResult(
                        upserted: upserted,
                        deletedIDs: deletedIDs,
                        newToken: newToken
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
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: "step.zone.v1")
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

    private static func envelope(from record: CKRecord) -> StepEntryEnvelope? {
        guard
            let idStr      = record["id"] as? String,
            let id         = UUID(uuidString: idStr),
            let ownerUID   = record["ownerUserID"] as? String,
            let date       = record["date"] as? Date,
            let stepCount  = record["stepCount"] as? NSNumber,
            let stepGoal   = record["stepGoal"] as? NSNumber,
            let awarded    = record["pointsAwarded"] as? NSNumber,
            let updatedAt  = record["updatedAt"] as? Date,
            let createdAt  = record["createdAt"] as? Date
        else { return nil }
        return StepEntryEnvelope(
            id: id,
            ownerUserID: ownerUID,
            date: date,
            stepCount: stepCount.intValue,
            stepGoal: stepGoal.intValue,
            pointsAwarded: awarded.intValue != 0,
            updatedAt: updatedAt,
            createdAt: createdAt
        )
    }
}
