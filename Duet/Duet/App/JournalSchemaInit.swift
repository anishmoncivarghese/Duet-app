import CloudKit
import Foundation

/// Registers CD_JournalEntry in the CloudKit Development schema.
/// Run once from an Xcode (development) build, then deploy via CloudKit Dashboard.
func registerJournalTypesInDevSchema() async {
    let key = "duet.cloudkit.journal.schema.v1.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-journal-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ journal-schema-init: zone creation failed")
        return
    }

    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_JournalEntry", [
            ("id",             UUID().uuidString as CKRecordValue),
            ("authorUserID",   "_" as CKRecordValue),
            ("authorName",     "_" as CKRecordValue),
            ("entryDate",      Date() as CKRecordValue),
            ("createdAt",      Date() as CKRecordValue),
            ("lastEditedAt",   Date() as CKRecordValue),
            ("lastAppendedAt", Date() as CKRecordValue),
            ("moodRaw",        "" as CKRecordValue),
            ("bodyCiphertext", Data() as CKRecordValue),
            ("bodyNonce",      Data() as CKRecordValue),
        ]),
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (key, value) in fields { record[key] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ journal-schema-init: registered \(typeName)")
        } else {
            print("⚙️ journal-schema-init: FAILED to register \(typeName)")
        }
    }

    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ journal-schema-init: done. Deploy Schema to Production in CloudKit Dashboard.")
}
