import CloudKit
import Foundation

/// Registers CD_RewardItem and CD_RewardRedemption in the CloudKit Development schema.
/// Run once from an Xcode (development) build, then deploy via CloudKit Dashboard.
func registerRewardsTypesInDevSchema() async {
    let key = "duet.cloudkit.rewards.schema.v1.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-rewards-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ rewards-schema-init: zone creation failed"); return
    }

    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_RewardItem", [
            ("id", UUID().uuidString as CKRecordValue),
            ("title", "_" as CKRecordValue),
            ("cost", NSNumber(value: 0)),
            ("iconName", "gift.fill" as CKRecordValue),
            ("isActive", NSNumber(value: 1)),
            ("sortOrder", NSNumber(value: 0)),
            ("createdAt", Date() as CKRecordValue),
        ]),
        ("CD_RewardRedemption", [
            ("id", UUID().uuidString as CKRecordValue),
            ("itemTitle", "_" as CKRecordValue),
            ("iconName", "gift.fill" as CKRecordValue),
            ("cost", NSNumber(value: 0)),
            ("isSpecialRequest", NSNumber(value: 0)),
            ("customText", "_" as CKRecordValue),
            ("redeemedByPartnerA", NSNumber(value: 1)),
            ("statusRaw", "pending" as CKRecordValue),
            ("redeemedAt", Date() as CKRecordValue),
            ("fulfilledAt", Date() as CKRecordValue),
        ]),
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (fKey, value) in fields { record[fKey] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ rewards-schema-init: registered \(typeName)")
        } else {
            print("⚙️ rewards-schema-init: FAILED to register \(typeName)")
        }
    }

    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ rewards-schema-init: done. Deploy Schema to Production in CloudKit Dashboard.")
}
