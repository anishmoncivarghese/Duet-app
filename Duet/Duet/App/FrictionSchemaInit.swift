import CloudKit
import Foundation

/// Registers CD_Conflict in the CloudKit Development schema.
/// Run once from an Xcode (development) build, then deploy via CloudKit Dashboard.
func registerFrictionTypesInDevSchema() async {
    let key = "duet.cloudkit.friction.schema.v1.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-friction-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ friction-schema-init: zone creation failed")
        return
    }

    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_Conflict", [
            ("id",           UUID().uuidString as CKRecordValue),
            ("createdAt",    Date() as CKRecordValue),
            ("occurredOn",   Date() as CKRecordValue),
            ("title",        "_" as CKRecordValue),
            ("topicRaw",     "other" as CKRecordValue),
            ("severityRaw",  "fight" as CKRecordValue),
            ("triggerRaw",   "_" as CKRecordValue),
            ("statusRaw",    "open" as CKRecordValue),
            ("resolvedAt",   Date() as CKRecordValue),
            ("resolvedByID", "_" as CKRecordValue),
            ("p1AuthorID",   "_" as CKRecordValue),
            ("p1Text",       "_" as CKRecordValue),
            ("p1MoodRaw",    "_" as CKRecordValue),
            ("p2AuthorID",   "_" as CKRecordValue),
            ("p2Text",       "_" as CKRecordValue),
            ("p2MoodRaw",    "_" as CKRecordValue),
        ]),
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (key, value) in fields { record[key] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ friction-schema-init: registered \(typeName)")
        } else {
            print("⚙️ friction-schema-init: FAILED to register \(typeName)")
        }
    }

    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ friction-schema-init: done. Deploy Schema to Production in CloudKit Dashboard.")
}
