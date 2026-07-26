import CloudKit
import Foundation

/// Registers CD_CycleEvent + CD_CycleSettings in the CloudKit Development schema.
/// Run once from an Xcode (development) build, then deploy via CloudKit Dashboard.
func registerCycleTypesInDevSchema() async {
    let key = "duet.cloudkit.cycle.schema.v1.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-cycle-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ cycle-schema-init: zone creation failed"); return
    }

    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_CycleEvent", [
            ("id",                UUID().uuidString as CKRecordValue),
            ("ownerUserID",       "_" as CKRecordValue),
            ("eventDate",         Date() as CKRecordValue),
            ("typeRaw",           "dailyLog" as CKRecordValue),
            ("createdAt",         Date() as CKRecordValue),
            ("payloadCiphertext", Data() as CKRecordValue),
            ("payloadNonce",      Data() as CKRecordValue),
        ]),
        ("CD_CycleSettings", [
            ("id",                         UUID().uuidString as CKRecordValue),
            ("ownerUserID",                "_" as CKRecordValue),
            ("tracksOwnCycle",             NSNumber(value: 0)),
            ("setupCompleted",             NSNumber(value: 0)),
            ("averageCycleLength",         NSNumber(value: 28)),
            ("averagePeriodLength",        NSNumber(value: 5)),
            ("ttcModeEnabled",             NSNumber(value: 0)),
            ("shareWithPartner",           NSNumber(value: 1)),
            ("showOnSharedCalendar",       NSNumber(value: 0)),
            ("partnerCareCardsEnabled",    NSNumber(value: 1)),
            ("partnerNotifyPeriodStart",   NSNumber(value: 1)),
            ("partnerNotifyFertileWindow", NSNumber(value: 0)),
            ("createdAt",                  Date() as CKRecordValue),
        ]),
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (fKey, value) in fields { record[fKey] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ cycle-schema-init: registered \(typeName)")
        } else {
            print("⚙️ cycle-schema-init: FAILED to register \(typeName)")
        }
    }

    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ cycle-schema-init: done. Deploy Schema to Production in CloudKit Dashboard.")
}
