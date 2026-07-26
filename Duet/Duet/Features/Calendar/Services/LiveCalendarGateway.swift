import CloudKit
import Foundation

final class LiveCalendarGateway: CalendarGateway, @unchecked Sendable {
    /// New events are written under this type, which the NSPersistentCloudKitContainer
    /// mirror has no entity for — so it can never import them as ghost rows or link/delete
    /// them (issues.md 2026-07-03).
    static let recordType = "DuetCalendarEvent"
    /// Pre-build-274 records. Read forever; NEVER bulk-deleted (their recordNames are the
    /// event UUIDs — a tombstone for that name deletes the local row on both phones).
    static let legacyRecordType = "CD_CalendarEvent"

    static func isCalendarRecordType(_ type: String) -> Bool {
        type == recordType || type == legacyRecordType
    }

    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID

    init(container: CKContainer, zoneID: CKRecordZone.ID, iAmInviter: Bool) {
        self.database = iAmInviter ? container.privateCloudDatabase : container.sharedCloudDatabase
        self.zoneID = zoneID
    }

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

    func saveEvent(_ env: CalendarEventEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record: CKRecord
        if let existing = try? await database.record(for: id) {
            record = existing
        } else {
            record = CKRecord(recordType: Self.recordType, recordID: id)
        }
        record["id"]                    = env.id.uuidString as NSString
        record["title"]                 = env.title as NSString
        record["startDate"]             = env.startDate as NSDate
        record["endDate"]               = env.endDate as NSDate
        record["isAllDay"]              = NSNumber(value: env.isAllDay)
        record["repeatsYearly"]         = NSNumber(value: env.repeatsYearly)
        record["location"]              = env.location as NSString
        record["note"]                  = env.note as NSString
        record["addedByUserID"]         = env.addedByUserID as NSString
        record["addedByName"]           = env.addedByName as NSString
        record["reminderMinutesBefore"] = NSNumber(value: env.reminderMinutesBefore)
        record["createdAt"]             = env.createdAt as NSDate
        addToShareHierarchy(record)
        _ = try await database.save(record)
    }

    func deleteEvent(id: UUID) async throws {
        let recordID = CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
        _ = try await database.deleteRecord(withID: recordID)
    }

    func fetchChanges(since: Data?) async throws -> CalendarZoneChanges {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var upserted: [CalendarEventEnvelope] = []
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
                      Self.isCalendarRecordType(record.recordType),
                      let env = Self.envelope(from: record) else { return }
                upserted.append(env)
            }
            op.recordWithIDWasDeletedBlock = { recordID, _ in
                if let id = UUID(uuidString: recordID.recordName) {
                    deletedIDs.append(id)
                }
            }
            op.recordZoneFetchResultBlock = { _, result in
                switch result {
                case .success(let outcome):
                    let newToken = try? NSKeyedArchiver.archivedData(
                        withRootObject: outcome.serverChangeToken,
                        requiringSecureCoding: true
                    )
                    cont.resume(returning: CalendarZoneChanges(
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

    func ensureSubscription() async throws {
        let subID = "calendar.zone.v1"
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: subID)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        info.shouldSendMutableContent = false
        sub.notificationInfo = info
        do {
            _ = try await database.save(sub)
        } catch let ck as CKError
            where ck.code == .serverRejectedRequest || ck.code == .permissionFailure {
            // Already exists
        }
    }

    static func envelope(from r: CKRecord) -> CalendarEventEnvelope? {
        guard
            let id = (r["id"] as? String).flatMap(UUID.init),
            let title = r["title"] as? String,
            let startDate = r["startDate"] as? Date,
            let endDate = r["endDate"] as? Date,
            let createdAt = r["createdAt"] as? Date
        else { return nil }
        return CalendarEventEnvelope(
            id: id,
            title: title,
            startDate: startDate,
            endDate: endDate,
            isAllDay: (r["isAllDay"] as? NSNumber)?.boolValue ?? false,
            repeatsYearly: (r["repeatsYearly"] as? NSNumber)?.boolValue ?? false,
            location: (r["location"] as? String) ?? "",
            note: (r["note"] as? String) ?? "",
            addedByUserID: (r["addedByUserID"] as? String) ?? "",
            addedByName: (r["addedByName"] as? String) ?? "",
            reminderMinutesBefore: (r["reminderMinutesBefore"] as? NSNumber)?.intValue ?? -1,
            createdAt: createdAt
        )
    }
}
