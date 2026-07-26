// Duet/Duet/Duet/Features/Rewards/Services/LiveRewardsGateway.swift
import CloudKit
import Foundation

final class LiveRewardsGateway: RewardsGateway, @unchecked Sendable {
    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID
    private static let itemType = "CD_RewardItem"
    private static let redemptionType = "CD_RewardRedemption"

    init(container: CKContainer, zoneID: CKRecordZone.ID, iAmInviter: Bool) {
        self.database = iAmInviter ? container.privateCloudDatabase : container.sharedCloudDatabase
        self.zoneID = zoneID
    }

    private func shareRoot() -> CKRecord.Reference {
        let rootID = CKRecord.ID(recordName: PairingConstants.pairingShareRootRecordName, zoneID: zoneID)
        return CKRecord.Reference(recordID: rootID, action: .none)
    }

    // MARK: - saveItem

    func saveItem(_ env: RewardItemEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let r: CKRecord
        if let existing = try? await database.record(for: id) {
            r = existing
        } else {
            r = CKRecord(recordType: Self.itemType, recordID: id)
        }
        applyItem(env, to: r)
        r.parent = shareRoot()
        _ = try await database.save(r)
    }

    func deleteItem(id: UUID) async throws {
        _ = try await database.deleteRecord(withID: CKRecord.ID(recordName: id.uuidString, zoneID: zoneID))
    }

    // MARK: - saveRedemption (field-scoped merge-retry)

    func saveRedemption(_ env: RewardRedemptionEnvelope, fulfilling: Bool) async throws {
        let recordID = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let r: CKRecord
        if let existing = try? await database.record(for: recordID) {
            r = existing
        } else {
            r = CKRecord(recordType: Self.redemptionType, recordID: recordID)
        }
        applyRedemption(env, to: r)
        r.parent = shareRoot()

        var toSave = r
        var attempt = 0
        while true {
            do {
                _ = try await database.save(toSave)
                return
            } catch let ck as CKError where ck.code == .serverRecordChanged && attempt < 3 {
                attempt += 1
                // Re-fetch authoritative server copy and apply ONLY the fields this device owns.
                guard let server = try? await database.record(for: recordID) else { continue }
                if fulfilling {
                    // Fulfiller owns only status and fulfilledAt.
                    server["statusRaw"] = env.statusRaw as NSString
                    server["fulfilledAt"] = env.fulfilledAt as NSDate?
                } else {
                    // Redeemer owns all content fields.
                    applyRedemption(env, to: server)
                }
                server.parent = shareRoot()
                toSave = server
            }
        }
    }

    // MARK: - Field application

    private func applyItem(_ e: RewardItemEnvelope, to r: CKRecord) {
        r["id"] = e.id.uuidString as NSString
        r["title"] = e.title as NSString
        r["cost"] = NSNumber(value: e.cost)
        r["iconName"] = e.iconName as NSString
        r["isActive"] = NSNumber(value: e.isActive)
        r["sortOrder"] = NSNumber(value: e.sortOrder)
        r["createdAt"] = e.createdAt as NSDate
    }

    private func applyRedemption(_ e: RewardRedemptionEnvelope, to r: CKRecord) {
        r["id"] = e.id.uuidString as NSString
        r["itemTitle"] = e.itemTitle as NSString
        r["iconName"] = e.iconName as NSString
        r["cost"] = NSNumber(value: e.cost)
        r["isSpecialRequest"] = NSNumber(value: e.isSpecialRequest)
        r["customText"] = e.customText as NSString?
        r["redeemedByPartnerA"] = NSNumber(value: e.redeemedByPartnerA)
        r["statusRaw"] = e.statusRaw as NSString
        r["redeemedAt"] = e.redeemedAt as NSDate
        r["fulfilledAt"] = e.fulfilledAt as NSDate?
    }

    // MARK: - fetchChanges

    func fetchChanges(since: Data?) async throws -> RewardsChangesResult {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var items: [RewardItemEnvelope] = []
            var redemptions: [RewardRedemptionEnvelope] = []
            var deletedItemIDs: [UUID] = []
            var deletedRedemptionIDs: [UUID] = []
            let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration(
                previousServerChangeToken: token, resultsLimit: nil, desiredKeys: nil)
            let op = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [zoneID], configurationsByRecordZoneID: [zoneID: config])
            op.recordWasChangedBlock = { _, result in
                guard case .success(let rec) = result else { return }
                if rec.recordType == Self.itemType, let e = Self.itemEnvelope(rec) {
                    items.append(e)
                } else if rec.recordType == Self.redemptionType, let e = Self.redemptionEnvelope(rec) {
                    redemptions.append(e)
                }
            }
            op.recordWithIDWasDeletedBlock = { rid, rtype in
                guard let uuid = UUID(uuidString: rid.recordName) else { return }
                if rtype == Self.itemType { deletedItemIDs.append(uuid) }
                else if rtype == Self.redemptionType { deletedRedemptionIDs.append(uuid) }
            }
            op.recordZoneFetchResultBlock = { _, result in
                switch result {
                case .success(let outcome):
                    let newToken = try? NSKeyedArchiver.archivedData(
                        withRootObject: outcome.serverChangeToken, requiringSecureCoding: true)
                    cont.resume(returning: RewardsChangesResult(
                        items: items, redemptions: redemptions,
                        deletedItemIDs: deletedItemIDs, deletedRedemptionIDs: deletedRedemptionIDs,
                        newToken: newToken))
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
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: "rewards.zone.v1")
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        info.shouldSendMutableContent = false
        sub.notificationInfo = info
        do { _ = try await database.save(sub) }
        catch let ck as CKError where ck.code == .serverRejectedRequest || ck.code == .permissionFailure { }
    }

    // MARK: - Parsing

    private static func itemEnvelope(_ r: CKRecord) -> RewardItemEnvelope? {
        guard let idStr = r["id"] as? String, let id = UUID(uuidString: idStr),
              let title = r["title"] as? String,
              let createdAt = r["createdAt"] as? Date else { return nil }
        return RewardItemEnvelope(
            id: id,
            title: title,
            cost: (r["cost"] as? NSNumber)?.intValue ?? 0,
            iconName: (r["iconName"] as? String) ?? "gift.fill",
            isActive: (r["isActive"] as? NSNumber)?.boolValue ?? true,
            sortOrder: (r["sortOrder"] as? NSNumber)?.intValue ?? 0,
            createdAt: createdAt)
    }

    private static func redemptionEnvelope(_ r: CKRecord) -> RewardRedemptionEnvelope? {
        guard let idStr = r["id"] as? String, let id = UUID(uuidString: idStr),
              let itemTitle = r["itemTitle"] as? String,
              let statusRaw = r["statusRaw"] as? String,
              let redeemedAt = r["redeemedAt"] as? Date else { return nil }
        return RewardRedemptionEnvelope(
            id: id,
            itemTitle: itemTitle,
            iconName: (r["iconName"] as? String) ?? "gift.fill",
            cost: (r["cost"] as? NSNumber)?.intValue ?? 0,
            isSpecialRequest: (r["isSpecialRequest"] as? NSNumber)?.boolValue ?? false,
            customText: r["customText"] as? String,
            redeemedByPartnerA: (r["redeemedByPartnerA"] as? NSNumber)?.boolValue ?? true,
            statusRaw: statusRaw,
            redeemedAt: redeemedAt,
            fulfilledAt: r["fulfilledAt"] as? Date)
    }
}
