// Duet/Duet/Features/Chores/Services/LiveChoresGateway.swift
import CloudKit
import Foundation

final class LiveChoresGateway: ChoresGateway, @unchecked Sendable {
    private let container: CKContainer
    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID

    private static let utcDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    init(container: CKContainer, zoneID: CKRecordZone.ID, iAmInviter: Bool) {
        self.container = container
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

    // MARK: — Save

    func saveChore(_ env: ChoreEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record: CKRecord
        if let existing = try? await database.record(for: id) {
            record = existing
        } else {
            record = CKRecord(recordType: "CD_Chore", recordID: id)
        }
        record["id"] = env.id.uuidString as NSString
        record["title"] = env.title as NSString
        record["cadenceRaw"] = env.cadenceRaw as NSString
        record["difficultyRaw"] = env.difficultyRaw as NSString
        record["timeOfDayRaw"] = env.timeOfDayRaw as NSString
        record["assignedToPartnerA"] = NSNumber(value: env.assignedToPartnerA)
        record["altStartsWithPartnerA"] = NSNumber(value: env.altStartsWithPartnerA)
        record["altReferenceDate"] = env.altReferenceDate as NSDate
        record["weekday"] = NSNumber(value: env.weekday)
        record["monthDay"] = NSNumber(value: env.monthDay)
        record["reminderMinutesSinceMidnight"] = NSNumber(value: env.reminderMinutesSinceMidnight)
        record["createdAt"] = env.createdAt as NSDate
        record["isActive"] = NSNumber(value: env.isActive)
        addToShareHierarchy(record)
        _ = try await database.save(record)
    }

    func saveChoreInstance(_ env: ChoreInstanceEnvelope) async throws {
        // Stable key so both phones reference the same CKRecord for the same instance
        let dateStr = Self.utcDateFormatter.string(from: env.dueDate)
        let recordName = "\(env.choreId.uuidString)_\(dateStr)"
        let id = CKRecord.ID(recordName: recordName, zoneID: zoneID)
        let record: CKRecord
        if let existing = try? await database.record(for: id) {
            record = existing
        } else {
            record = CKRecord(recordType: "CD_ChoreInstance", recordID: id)
        }
        record["choreId"] = env.choreId.uuidString as NSString
        record["dueDate"] = env.dueDate as NSDate
        record["choreTitle"] = env.choreTitle as NSString
        record["difficultyRaw"] = env.difficultyRaw as NSString
        record["timeOfDayRaw"] = env.timeOfDayRaw as NSString
        record["assignedToPartnerA"] = NSNumber(value: env.assignedToPartnerA)
        if let at = env.completedAt { record["completedAt"] = at as NSDate }
        if let by = env.completedByPartnerA { record["completedByPartnerA"] = NSNumber(value: by) }
        record["pointsAwarded"] = NSNumber(value: env.pointsAwarded)
        if let n = env.lastNudgedAt { record["lastNudgedAt"] = n as NSDate }
        addToShareHierarchy(record)
        _ = try await database.save(record)
    }

    func savePointsEntry(_ env: PointsEntryEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: "CD_PointsLedgerEntry", recordID: id)
        record["id"] = env.id.uuidString as NSString
        record["earnedByPartnerA"] = NSNumber(value: env.earnedByPartnerA)
        record["points"] = NSNumber(value: env.points)
        record["choreTitle"] = env.choreTitle as NSString
        if let iid = env.choreInstanceId { record["choreInstanceId"] = iid.uuidString as NSString }
        record["isBonus"] = NSNumber(value: env.isBonus)
        record["earnedAt"] = env.earnedAt as NSDate
        record["monthKey"] = env.monthKey as NSString
        addToShareHierarchy(record)
        _ = try await database.save(record)
    }

    func saveNudgeEvent(_ env: NudgeEventEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: "CD_NudgeEvent", recordID: id)
        record["id"] = env.id.uuidString as NSString
        record["choreInstanceId"] = env.choreInstanceId.uuidString as NSString
        record["choreTitle"] = env.choreTitle as NSString
        record["sentByPartnerA"] = NSNumber(value: env.sentByPartnerA)
        record["sentAt"] = env.sentAt as NSDate
        record["isCompletion"] = NSNumber(value: env.isCompletion)
        addToShareHierarchy(record)
        _ = try await database.save(record)
    }

    // MARK: — Fetch

    func fetchChanges(since: Data?) async throws -> ChoresZoneChanges {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var chores: [ChoreEnvelope] = []
            var instances: [ChoreInstanceEnvelope] = []
            var pointsEntries: [PointsEntryEnvelope] = []
            var nudgeEvents: [NudgeEventEnvelope] = []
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
                case "CD_Chore":
                    if let c = Self.chore(from: record) { chores.append(c) }
                case "CD_ChoreInstance":
                    if let i = Self.choreInstance(from: record) { instances.append(i) }
                case "CD_PointsLedgerEntry":
                    if let p = Self.pointsEntry(from: record) { pointsEntries.append(p) }
                case "CD_NudgeEvent":
                    if let n = Self.nudgeEvent(from: record) { nudgeEvents.append(n) }
                default: break
                }
            }
            op.recordZoneFetchResultBlock = { _, result in
                switch result {
                case .success(let outcome):
                    let newToken = try? NSKeyedArchiver.archivedData(
                        withRootObject: outcome.serverChangeToken,
                        requiringSecureCoding: true
                    )
                    cont.resume(returning: ChoresZoneChanges(
                        chores: chores, instances: instances,
                        pointsEntries: pointsEntries, nudgeEvents: nudgeEvents,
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

    // MARK: — Subscription

    func ensureSubscription() async throws {
        let subID = "chores.zone.v1"
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: subID)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        info.shouldSendMutableContent = false
        sub.notificationInfo = info
        do {
            _ = try await database.save(sub)
        } catch let ck as CKError where ck.code == .serverRejectedRequest || ck.code == .permissionFailure {
            // Already exists — not fatal
        }
    }

    // MARK: — Record → Envelope

    private static func chore(from r: CKRecord) -> ChoreEnvelope? {
        guard let id = (r["id"] as? String).flatMap(UUID.init),
              let title = r["title"] as? String,
              let cadenceRaw = r["cadenceRaw"] as? String,
              let difficultyRaw = r["difficultyRaw"] as? String,
              let timeOfDayRaw = r["timeOfDayRaw"] as? String,
              let createdAt = r["createdAt"] as? Date else { return nil }
        return ChoreEnvelope(
            id: id,
            title: title,
            cadenceRaw: cadenceRaw,
            difficultyRaw: difficultyRaw,
            timeOfDayRaw: timeOfDayRaw,
            assignedToPartnerA: (r["assignedToPartnerA"] as? NSNumber)?.boolValue ?? true,
            altStartsWithPartnerA: (r["altStartsWithPartnerA"] as? NSNumber)?.boolValue ?? true,
            altReferenceDate: (r["altReferenceDate"] as? Date) ?? createdAt,
            weekday: (r["weekday"] as? NSNumber)?.intValue ?? 1,
            monthDay: (r["monthDay"] as? NSNumber)?.intValue ?? 1,
            reminderMinutesSinceMidnight: (r["reminderMinutesSinceMidnight"] as? NSNumber)?.intValue ?? -1,
            createdAt: createdAt,
            isActive: (r["isActive"] as? NSNumber)?.boolValue ?? true
        )
    }

    private static func choreInstance(from r: CKRecord) -> ChoreInstanceEnvelope? {
        guard let choreId = (r["choreId"] as? String).flatMap(UUID.init),
              let dueDate = r["dueDate"] as? Date,
              let choreTitle = r["choreTitle"] as? String else { return nil }
        let completedByPartnerA: Bool? = (r["completedByPartnerA"] as? NSNumber).map { $0.boolValue }
        return ChoreInstanceEnvelope(
            choreId: choreId,
            dueDate: dueDate,
            choreTitle: choreTitle,
            difficultyRaw: (r["difficultyRaw"] as? String) ?? ChoreDifficulty.medium.rawValue,
            timeOfDayRaw: (r["timeOfDayRaw"] as? String) ?? ChoreTimeOfDay.anytime.rawValue,
            assignedToPartnerA: (r["assignedToPartnerA"] as? NSNumber)?.boolValue ?? true,
            completedAt: r["completedAt"] as? Date,
            completedByPartnerA: completedByPartnerA,
            pointsAwarded: (r["pointsAwarded"] as? NSNumber)?.intValue ?? 0,
            lastNudgedAt: r["lastNudgedAt"] as? Date
        )
    }

    private static func pointsEntry(from r: CKRecord) -> PointsEntryEnvelope? {
        guard let id = (r["id"] as? String).flatMap(UUID.init),
              let earnedAt = r["earnedAt"] as? Date,
              let monthKey = r["monthKey"] as? String else { return nil }
        return PointsEntryEnvelope(
            id: id,
            earnedByPartnerA: (r["earnedByPartnerA"] as? NSNumber)?.boolValue ?? true,
            points: (r["points"] as? NSNumber)?.intValue ?? 0,
            choreTitle: (r["choreTitle"] as? String) ?? "",
            choreInstanceId: (r["choreInstanceId"] as? String).flatMap(UUID.init),
            isBonus: (r["isBonus"] as? NSNumber)?.boolValue ?? false,
            earnedAt: earnedAt,
            monthKey: monthKey
        )
    }

    private static func nudgeEvent(from r: CKRecord) -> NudgeEventEnvelope? {
        guard let id = (r["id"] as? String).flatMap(UUID.init),
              let choreInstanceId = (r["choreInstanceId"] as? String).flatMap(UUID.init),
              let sentAt = r["sentAt"] as? Date else { return nil }
        return NudgeEventEnvelope(
            id: id,
            choreInstanceId: choreInstanceId,
            choreTitle: (r["choreTitle"] as? String) ?? "",
            sentByPartnerA: (r["sentByPartnerA"] as? NSNumber)?.boolValue ?? true,
            sentAt: sentAt,
            isCompletion: (r["isCompletion"] as? NSNumber)?.boolValue ?? false
        )
    }
}
