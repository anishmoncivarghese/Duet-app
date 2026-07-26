import CloudKit
import Foundation

// Dev-only CloudKit schema registration for the types still defined inline in DuetApp.
// Moved out of DuetApp.swift to keep it under the SwiftLint 700-line limit. These run only
// in #if DEBUG builds (see the call sites in DuetApp.task). Each creates+deletes a throwaway
// private-DB zone to register CD_ types in the Development schema for a Production deploy.

/// Creates placeholder records of every messaging record type in a temporary
/// private-DB zone, then immediately deletes them. The ONLY purpose is to register
/// these record types in the CloudKit **Development** schema so they can be deployed
/// to Production via the CloudKit Dashboard.
///
/// Call this ONCE from an Xcode (development) build. After the types appear in the
/// Development schema, go to icloud.developer.apple.com → Deploy Schema Changes to Production.
func registerMessagingTypesInDevSchema() async {
    let key = "duet.cloudkit.schema.v1.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-init-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ schema-init: zone creation failed — try again")
        return
    }

    // Define every field LiveMessagingGateway saves so they land in the schema too.
    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_Message", [
            ("id",                   UUID().uuidString as CKRecordValue),
            ("threadID",             UUID().uuidString as CKRecordValue),
            ("senderUserRecordName", "_" as CKRecordValue),
            ("senderDisplayName",    "_" as CKRecordValue),
            ("threadDisplayName",    "_" as CKRecordValue),
            ("sentAt",               Date() as CKRecordValue),
            ("contentKindRaw",       "text" as CKRecordValue),
            ("ciphertext",           Data() as CKRecordValue),
            ("nonce",                Data() as CKRecordValue),
            ("assetRef",             "_" as CKRecordValue),
            ("assetSize",            NSNumber(value: 0))
        ]),
        ("CD_Thread", [
            ("id",            UUID().uuidString as CKRecordValue),
            ("parentKindRaw", "standalone" as CKRecordValue),
            ("parentID",      UUID().uuidString as CKRecordValue),
            ("createdAt",     Date() as CKRecordValue),
            ("lastActivity",  Date() as CKRecordValue)
        ]),
        ("CD_Memory", [
            ("id",                        UUID().uuidString as CKRecordValue),
            ("title",                     "_" as CKRecordValue),
            ("emoji",                     "💭" as CKRecordValue),
            ("createdAt",                 Date() as CKRecordValue),
            ("createdByUserRecordName",   "_" as CKRecordValue),
            ("threadID",                  UUID().uuidString as CKRecordValue)
        ]),
        ("CD_Reaction", [
            ("id",                    UUID().uuidString as CKRecordValue),
            ("messageID",             UUID().uuidString as CKRecordValue),
            ("senderUserRecordName",  "_" as CKRecordValue),
            ("emoji",                 "❤️" as CKRecordValue),
            ("sentAt",                Date() as CKRecordValue)
        ]),
        ("CD_EncryptedAsset", [
            ("id", UUID().uuidString as CKRecordValue)
        ])
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (key, value) in fields { record[key] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ schema-init: registered \(typeName)")
        } else {
            print("⚙️ schema-init: FAILED to register \(typeName)")
        }
    }

    // Clean up all placeholder records and the temporary zone.
    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ schema-init: done. Refresh CloudKit Dashboard → Deploy Schema to Production.")
}

/// Registers CD_Rule and CD_RuleVersion in the CloudKit Development schema.
/// Run once from an Xcode (development) build, then deploy via CloudKit Dashboard.
func registerRulesTypesInDevSchema() async {
    let key = "duet.cloudkit.rules.schema.v1.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-rules-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ rules-schema-init: zone creation failed")
        return
    }

    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_Rule", [
            ("id",                        UUID().uuidString as CKRecordValue),
            ("tagRaw",                    "misc" as CKRecordValue),
            ("createdAt",                 Date() as CKRecordValue),
            ("createdByUserRecordName",   "_" as CKRecordValue),
        ]),
        ("CD_RuleVersion", [
            ("id",                        UUID().uuidString as CKRecordValue),
            ("ruleID",                    UUID().uuidString as CKRecordValue),
            ("ruleTagRaw",                "misc" as CKRecordValue),
            ("stateRaw",                  "proposed" as CKRecordValue),
            ("ciphertext",                Data() as CKRecordValue),
            ("nonce",                     Data() as CKRecordValue),
            ("proposedAt",                Date() as CKRecordValue),
            ("proposedByUserRecordName",  "_" as CKRecordValue),
            ("proposedByDisplayName",     "_" as CKRecordValue),
            ("isDeletionRequest",         NSNumber(value: false) as CKRecordValue),
        ]),
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (key, value) in fields { record[key] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ rules-schema-init: registered \(typeName)")
        } else {
            print("⚙️ rules-schema-init: FAILED to register \(typeName)")
        }
    }

    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ rules-schema-init: done. Deploy Schema to Production in CloudKit Dashboard.")
}

/// Registers CD_PartnerLocation in the CloudKit Development schema.
/// Run once from an Xcode (development) build, then deploy via CloudKit Dashboard.
/// Registers `CD_MessagePing` (public-DB message-notification ping) in the Development
/// schema so the receiver's `CKQuerySubscription` can be created before any ping exists.
/// Writes + deletes one record in the PUBLIC default zone — no custom zone, so this is
/// free of the private-DB schema-init zone-storm pitfall (see issues.md 2026-06-07).
func registerMessagePingTypeInDevSchema() async {
    let key = "duet.cloudkit.messageping.schema.v1.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }
    let db = CKContainer(identifier: "iCloud.com.anishvarghese.Duet").publicCloudDatabase
    let record = CKRecord(
        recordType: "CD_MessagePing",
        recordID: CKRecord.ID(recordName: "schema-msgping-\(UUID().uuidString)")
    )
    record["senderDisplayName"] = "_" as CKRecordValue
    record["threadDisplayName"] = "_" as CKRecordValue
    record["threadID"] = "_" as CKRecordValue
    record["contentKindRaw"] = "text" as CKRecordValue
    record["ciphertext"] = Data() as CKRecordValue
    record["nonce"] = Data() as CKRecordValue
    record["sentAt"] = Date() as CKRecordValue
    if let saved = try? await db.save(record) {
        _ = try? await db.deleteRecord(withID: saved.recordID)
        UserDefaults.standard.set(true, forKey: key)
        print("⚙️ messageping-schema-init: registered CD_MessagePing. Deploy to Production before release.")
    } else {
        print("⚙️ messageping-schema-init: FAILED to register CD_MessagePing")
    }
}

func registerLocationTypeInDevSchema() async {
    let key = "duet.cloudkit.location.schema.v2.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }
    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-location-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ location-schema-init: zone creation failed")
        return
    }

    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_PartnerLocation", [
            ("userRecordName", "_" as CKRecordValue),
            ("latitude",       0.0 as CKRecordValue),
            ("longitude",      0.0 as CKRecordValue),
            ("accuracy",       0.0 as CKRecordValue),
            ("updatedAt",      Date() as CKRecordValue),
            ("batteryLevel",   Float(0) as CKRecordValue),
            ("isCharging",     NSNumber(value: 0) as CKRecordValue),
        ]),
        ("CD_LocationRequest", [
            ("requesterUserRecordName", "_" as CKRecordValue),
            ("requestedAt",             Date() as CKRecordValue),
            ("requestID",               "_" as CKRecordValue),
        ]),
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (key, value) in fields { record[key] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ location-schema-init: registered \(typeName)")
        } else {
            print("⚙️ location-schema-init: FAILED to register \(typeName)")
        }
    }
    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ location-schema-init: done. Deploy Schema to Production in CloudKit Dashboard.")
}
