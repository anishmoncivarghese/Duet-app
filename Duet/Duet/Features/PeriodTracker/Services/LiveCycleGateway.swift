// Duet/Duet/Duet/Features/PeriodTracker/Services/LiveCycleGateway.swift
import CloudKit
import Foundation

final class LiveCycleGateway: CycleGateway, @unchecked Sendable {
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

    // MARK: - saveEvent

    func saveEvent(_ env: CycleEventEnvelope) async throws {
        let recordID = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record: CKRecord
        if let existing = try? await database.record(for: recordID) {
            record = existing
        } else {
            record = CKRecord(recordType: "CD_CycleEvent", recordID: recordID)
        }
        record["id"]                = env.id.uuidString as NSString
        record["ownerUserID"]       = env.ownerUserID as NSString
        record["eventDate"]         = env.eventDate as NSDate
        record["typeRaw"]           = env.typeRaw as NSString
        record["createdAt"]         = env.createdAt as NSDate
        record["payloadCiphertext"] = env.payloadCiphertext as NSData
        record["payloadNonce"]      = env.payloadNonce as NSData
        record.parent = shareRoot()
        _ = try await database.save(record)
    }

    // MARK: - saveSettings

    func saveSettings(_ env: CycleSettingsEnvelope) async throws {
        let recordID = CKRecord.ID(recordName: "settings-\(env.id.uuidString)", zoneID: zoneID)
        let record: CKRecord
        if let existing = try? await database.record(for: recordID) {
            record = existing
        } else {
            record = CKRecord(recordType: "CD_CycleSettings", recordID: recordID)
        }
        record["id"]                         = env.id.uuidString as NSString
        record["ownerUserID"]                = env.ownerUserID as NSString
        record["tracksOwnCycle"]             = NSNumber(value: env.tracksOwnCycle ? 1 : 0)
        record["setupCompleted"]             = NSNumber(value: env.setupCompleted ? 1 : 0)
        record["averageCycleLength"]         = env.averageCycleLength as NSNumber
        record["averagePeriodLength"]        = env.averagePeriodLength as NSNumber
        record["ttcModeEnabled"]             = NSNumber(value: env.ttcModeEnabled ? 1 : 0)
        record["shareWithPartner"]           = NSNumber(value: env.shareWithPartner ? 1 : 0)
        record["showOnSharedCalendar"]       = NSNumber(value: env.showOnSharedCalendar ? 1 : 0)
        record["partnerCareCardsEnabled"]    = NSNumber(value: env.partnerCareCardsEnabled ? 1 : 0)
        record["partnerNotifyPeriodStart"]   = NSNumber(value: env.partnerNotifyPeriodStart ? 1 : 0)
        record["partnerNotifyFertileWindow"] = NSNumber(value: env.partnerNotifyFertileWindow ? 1 : 0)
        record["createdAt"]                  = env.createdAt as NSDate
        record.parent = shareRoot()
        _ = try await database.save(record)
    }

    // MARK: - deleteEvent

    func deleteEvent(id: UUID) async throws {
        _ = try await database.deleteRecord(
            withID: CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
        )
    }

    // MARK: - fetchChanges

    func fetchChanges(since: Data?) async throws -> CycleChangesResult {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var upsertedEvents: [CycleEventEnvelope] = []
            var upsertedSettings: [CycleSettingsEnvelope] = []
            var deletedIDs: [UUID] = []

            let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration(
                previousServerChangeToken: token, resultsLimit: nil, desiredKeys: nil
            )
            let op = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [zoneID],
                configurationsByRecordZoneID: [zoneID: config]
            )
            op.recordWasChangedBlock = { _, result in
                guard case .success(let record) = result else { return }
                if record.recordType == "CD_CycleEvent",
                   let env = Self.eventEnvelope(from: record) {
                    upsertedEvents.append(env)
                } else if record.recordType == "CD_CycleSettings",
                          let env = Self.settingsEnvelope(from: record) {
                    upsertedSettings.append(env)
                }
            }
            op.recordWithIDWasDeletedBlock = { recordID, recordType in
                guard recordType == "CD_CycleEvent",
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
                    cont.resume(returning: CycleChangesResult(
                        upsertedEvents: upsertedEvents,
                        upsertedSettings: upsertedSettings,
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
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: "cycle.zone.v1")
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

    private static func eventEnvelope(from record: CKRecord) -> CycleEventEnvelope? {
        guard
            let idStr      = record["id"] as? String,
            let id         = UUID(uuidString: idStr),
            let ownerUID   = record["ownerUserID"] as? String,
            let eventDate  = record["eventDate"] as? Date,
            let typeRaw    = record["typeRaw"] as? String,
            let createdAt  = record["createdAt"] as? Date,
            let ciphertext = record["payloadCiphertext"] as? Data,
            let nonce      = record["payloadNonce"] as? Data
        else { return nil }
        return CycleEventEnvelope(
            id: id, ownerUserID: ownerUID, eventDate: eventDate,
            typeRaw: typeRaw, createdAt: createdAt,
            payloadCiphertext: ciphertext, payloadNonce: nonce
        )
    }

    private static func settingsEnvelope(from record: CKRecord) -> CycleSettingsEnvelope? {
        guard
            let idStr     = record["id"] as? String,
            let id        = UUID(uuidString: idStr),
            let ownerUID  = record["ownerUserID"] as? String,
            let createdAt = record["createdAt"] as? Date
        else { return nil }
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            (record[key] as? NSNumber).map { $0 != 0 } ?? fallback
        }
        func int(_ key: String, _ fallback: Int) -> Int {
            (record[key] as? NSNumber).map { $0.intValue } ?? fallback
        }
        return CycleSettingsEnvelope(
            id: id, ownerUserID: ownerUID,
            tracksOwnCycle:             bool("tracksOwnCycle", false),
            setupCompleted:             bool("setupCompleted", false),
            averageCycleLength:         int("averageCycleLength", 28),
            averagePeriodLength:        int("averagePeriodLength", 5),
            ttcModeEnabled:             bool("ttcModeEnabled", false),
            shareWithPartner:           bool("shareWithPartner", true),
            showOnSharedCalendar:       bool("showOnSharedCalendar", false),
            partnerCareCardsEnabled:    bool("partnerCareCardsEnabled", true),
            partnerNotifyPeriodStart:   bool("partnerNotifyPeriodStart", true),
            partnerNotifyFertileWindow: bool("partnerNotifyFertileWindow", false),
            createdAt: createdAt
        )
    }
}
