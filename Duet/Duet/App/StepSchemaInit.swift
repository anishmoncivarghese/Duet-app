// Duet/Duet/Duet/App/StepSchemaInit.swift
import CloudKit
import Foundation

/// Registers CD_StepEntry in the CloudKit Development schema.
/// Run once from an Xcode (development) build, then deploy via CloudKit Dashboard.
func registerStepTypesInDevSchema() async {
    let key = "duet.cloudkit.step.schema.v1.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-step-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ step-schema-init: zone creation failed"); return
    }

    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_StepEntry", [
            ("id",            UUID().uuidString as CKRecordValue),
            ("ownerUserID",   "_" as CKRecordValue),
            ("date",          Date() as CKRecordValue),
            ("stepCount",     NSNumber(value: 0)),
            ("stepGoal",      NSNumber(value: 10_000)),
            ("pointsAwarded", NSNumber(value: 0)),
            ("updatedAt",     Date() as CKRecordValue),
            ("createdAt",     Date() as CKRecordValue),
        ]),
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (fKey, value) in fields { record[fKey] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ step-schema-init: registered \(typeName)")
        } else {
            print("⚙️ step-schema-init: FAILED to register \(typeName)")
        }
    }

    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ step-schema-init: done. Deploy Schema to Production in CloudKit Dashboard.")
}
