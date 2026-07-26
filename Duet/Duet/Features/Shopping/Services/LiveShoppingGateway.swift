// Duet/Duet/Duet/Features/Shopping/Services/LiveShoppingGateway.swift
import CloudKit
import Foundation

final class LiveShoppingGateway: ShoppingGateway, @unchecked Sendable {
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

    // MARK: - saveList

    func saveList(_ env: ShoppingListEnvelope) async throws {
        let recordID = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record: CKRecord
        if let existing = try? await database.record(for: recordID) {
            record = existing
        } else {
            record = CKRecord(recordType: "CD_ShoppingList", recordID: recordID)
        }
        record["id"]              = env.id.uuidString as NSString
        record["name"]            = env.name as NSString
        record["createdAt"]       = env.createdAt as NSDate
        record["archivedAt"]      = env.archivedAt as NSDate?
        record["statusRaw"]       = env.statusRaw as NSString
        record["createdByUserID"] = env.createdByUserID as NSString
        record["createdByName"]   = env.createdByName as NSString
        addToShareHierarchy(record)
        _ = try await database.save(record)
    }

    // MARK: - saveItem

    func saveItem(_ env: ShoppingItemEnvelope) async throws {
        let recordID = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record: CKRecord
        if let existing = try? await database.record(for: recordID) {
            record = existing
        } else {
            record = CKRecord(recordType: "CD_ShoppingItem", recordID: recordID)
        }
        record["id"]              = env.id.uuidString as NSString
        record["listID"]          = env.listID.uuidString as NSString
        record["name"]            = env.name as NSString
        record["quantity"]        = env.quantity as NSString
        record["categoryRaw"]     = env.categoryRaw as NSString
        record["sortOrder"]       = NSNumber(value: env.sortOrder)
        record["addedByUserID"]   = env.addedByUserID as NSString
        record["addedByName"]     = env.addedByName as NSString
        record["checkedAt"]       = env.checkedAt as NSDate?
        record["checkedByUserID"] = env.checkedByUserID as NSString?
        record["checkedByName"]   = env.checkedByName as NSString?
        addToShareHierarchy(record)
        _ = try await database.save(record)
    }

    // MARK: - deleteList / deleteItem

    func deleteList(id: UUID) async throws {
        _ = try await database.deleteRecord(withID: CKRecord.ID(recordName: id.uuidString, zoneID: zoneID))
    }

    func deleteItem(id: UUID) async throws {
        _ = try await database.deleteRecord(withID: CKRecord.ID(recordName: id.uuidString, zoneID: zoneID))
    }

    // MARK: - fetchChanges

    func fetchChanges(since: Data?) async throws -> ShoppingZoneChanges {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var upsertedLists: [ShoppingListEnvelope] = []
            var upsertedItems: [ShoppingItemEnvelope] = []
            var deletedListIDs: [UUID] = []
            var deletedItemIDs: [UUID] = []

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
                case "CD_ShoppingList":
                    if let env = Self.listEnvelope(from: record) { upsertedLists.append(env) }
                case "CD_ShoppingItem":
                    if let env = Self.itemEnvelope(from: record) { upsertedItems.append(env) }
                default:
                    break
                }
            }
            op.recordWithIDWasDeletedBlock = { recordID, recordType in
                guard let id = UUID(uuidString: recordID.recordName) else { return }
                switch recordType {
                case "CD_ShoppingList": deletedListIDs.append(id)
                case "CD_ShoppingItem": deletedItemIDs.append(id)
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
                    cont.resume(returning: ShoppingZoneChanges(
                        upsertedLists: upsertedLists,
                        upsertedItems: upsertedItems,
                        deletedListIDs: deletedListIDs,
                        deletedItemIDs: deletedItemIDs,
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
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: "shopping.zone.v1")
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

    private static func listEnvelope(from r: CKRecord) -> ShoppingListEnvelope? {
        guard
            let id = (r["id"] as? String).flatMap(UUID.init),
            let name = r["name"] as? String,
            let createdAt = r["createdAt"] as? Date,
            let statusRaw = r["statusRaw"] as? String
        else { return nil }
        return ShoppingListEnvelope(
            id: id, name: name, createdAt: createdAt,
            archivedAt: r["archivedAt"] as? Date,
            statusRaw: statusRaw,
            createdByUserID: (r["createdByUserID"] as? String) ?? "",
            createdByName: (r["createdByName"] as? String) ?? ""
        )
    }

    private static func itemEnvelope(from r: CKRecord) -> ShoppingItemEnvelope? {
        guard
            let id = (r["id"] as? String).flatMap(UUID.init),
            let listID = (r["listID"] as? String).flatMap(UUID.init),
            let name = r["name"] as? String
        else { return nil }
        return ShoppingItemEnvelope(
            id: id, listID: listID, name: name,
            quantity: (r["quantity"] as? String) ?? "",
            categoryRaw: (r["categoryRaw"] as? String) ?? ShoppingCategory.other.rawValue,
            sortOrder: (r["sortOrder"] as? NSNumber)?.intValue ?? 0,
            addedByUserID: (r["addedByUserID"] as? String) ?? "",
            addedByName: (r["addedByName"] as? String) ?? "",
            checkedAt: r["checkedAt"] as? Date,
            checkedByUserID: r["checkedByUserID"] as? String,
            checkedByName: r["checkedByName"] as? String
        )
    }
}
