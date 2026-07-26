import CloudKit
import Foundation

/// Registers CD_CalendarEvent, CD_HouseholdBudget, CD_ExpenseCategory, CD_Expense, and
/// CD_RecurringExpense in the CloudKit Development schema.
/// Run once from an Xcode (development) build, then deploy via CloudKit Dashboard.
func registerCalendarAndExpenseTypesInDevSchema() async {
    let key = "duet.cloudkit.calendar-expense.schema.v2.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-cal-exp-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ cal-exp-schema-init: zone creation failed")
        return
    }

    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_CalendarEvent", [
            ("id",                    UUID().uuidString as CKRecordValue),
            ("title",                 "_" as CKRecordValue),
            ("startDate",             Date() as CKRecordValue),
            ("endDate",               Date() as CKRecordValue),
            ("isAllDay",              NSNumber(value: false)),
            ("repeatsYearly",         NSNumber(value: false)),
            ("location",              "" as CKRecordValue),
            ("note",                  "" as CKRecordValue),
            ("addedByUserID",         "_" as CKRecordValue),
            ("addedByName",           "_" as CKRecordValue),
            ("reminderMinutesBefore", NSNumber(value: -1)),
            ("createdAt",             Date() as CKRecordValue),
        ]),
        ("CD_HouseholdBudget", [
            ("id",                UUID().uuidString as CKRecordValue),
            ("totalMonthlyLimit", NSNumber(value: 0.0)),
            ("currencyCode",      "INR" as CKRecordValue),
            ("budgetResetDay",    NSNumber(value: 1)),
            ("createdAt",         Date() as CKRecordValue),
        ]),
        ("CD_ExpenseCategory", [
            ("id",           UUID().uuidString as CKRecordValue),
            ("name",         "_" as CKRecordValue),
            ("emoji",        "💰" as CKRecordValue),
            ("monthlyLimit", NSNumber(value: 0.0)),
            ("sortOrder",    NSNumber(value: 0)),
            ("isBuiltIn",    NSNumber(value: false)),
            ("createdAt",    Date() as CKRecordValue),
        ]),
        ("CD_Expense", [
            ("id",                 UUID().uuidString as CKRecordValue),
            ("title",              "_" as CKRecordValue),
            ("amount",             NSNumber(value: 0.0)),
            ("date",               Date() as CKRecordValue),
            ("addedByUserID",      "_" as CKRecordValue),
            ("addedByName",        "_" as CKRecordValue),
            ("note",               "" as CKRecordValue),
            ("recurringSourceID",  "" as CKRecordValue),
            ("categoryID",         UUID().uuidString as CKRecordValue),
            ("wasManuallyDeleted", NSNumber(value: false)),
            ("createdAt",          Date() as CKRecordValue),
        ]),
        ("CD_RecurringExpense", [
            ("id",            UUID().uuidString as CKRecordValue),
            ("title",         "_" as CKRecordValue),
            ("amount",        NSNumber(value: 0.0)),
            ("dayOfMonth",    NSNumber(value: 1)),
            ("addedByUserID", "_" as CKRecordValue),
            ("addedByName",   "_" as CKRecordValue),
            ("note",          "" as CKRecordValue),
            ("categoryID",    UUID().uuidString as CKRecordValue),
            ("isActive",      NSNumber(value: true)),
            ("endDate",       Date() as CKRecordValue),
            ("createdAt",     Date() as CKRecordValue),
        ]),
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (key, value) in fields { record[key] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ cal-exp-schema-init: registered \(typeName)")
        } else {
            print("⚙️ cal-exp-schema-init: FAILED to register \(typeName)")
        }
    }

    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ cal-exp-schema-init: done. Deploy Schema to Production in CloudKit Dashboard.")
}

/// Registers CD_ShoppingList and CD_ShoppingItem in the CloudKit Development schema.
/// Run once from an Xcode (development) build, then deploy via CloudKit Dashboard.
func registerShoppingTypesInDevSchema() async {
    let key = "duet.cloudkit.shopping.schema.v1.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-shopping-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ shopping-schema-init: zone creation failed")
        return
    }

    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_ShoppingList", [
            ("id",              UUID().uuidString as CKRecordValue),
            ("name",            "_" as CKRecordValue),
            ("createdAt",       Date() as CKRecordValue),
            ("archivedAt",      Date() as CKRecordValue),
            ("statusRaw",       "active" as CKRecordValue),
            ("createdByUserID", "_" as CKRecordValue),
            ("createdByName",   "_" as CKRecordValue),
        ]),
        ("CD_ShoppingItem", [
            ("id",             UUID().uuidString as CKRecordValue),
            ("listID",         UUID().uuidString as CKRecordValue),
            ("name",           "_" as CKRecordValue),
            ("quantity",       "" as CKRecordValue),
            ("categoryRaw",    "other" as CKRecordValue),
            ("sortOrder",      NSNumber(value: 0)),
            ("addedByUserID",  "_" as CKRecordValue),
            ("addedByName",    "_" as CKRecordValue),
            ("checkedAt",      Date() as CKRecordValue),
            ("checkedByUserID","_" as CKRecordValue),
            ("checkedByName",  "_" as CKRecordValue),
        ]),
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (key, value) in fields { record[key] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ shopping-schema-init: registered \(typeName)")
        } else {
            print("⚙️ shopping-schema-init: FAILED to register \(typeName)")
        }
    }

    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ shopping-schema-init: done. Deploy Schema to Production in CloudKit Dashboard.")
}

func registerChoreTypesInDevSchema() async {
    let key = "duet.cloudkit.chores.schema.v1.registered"
    guard !UserDefaults.standard.bool(forKey: key) else { return }

    let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
    let db = ck.privateCloudDatabase
    let zoneName = "schema-chores-\(UUID().uuidString.prefix(8))"
    let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    guard (try? await db.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])) != nil else {
        print("⚙️ chores-schema-init: zone creation failed"); return
    }

    let templates: [(String, [(String, CKRecordValue)])] = [
        ("CD_Chore", [
            ("id", UUID().uuidString as CKRecordValue), ("title", "_" as CKRecordValue),
            ("cadenceRaw", "daily" as CKRecordValue), ("difficultyRaw", "medium" as CKRecordValue),
            ("timeOfDayRaw", "anytime" as CKRecordValue),
            ("assignedToPartnerA", NSNumber(value: true)), ("altStartsWithPartnerA", NSNumber(value: true)),
            ("altReferenceDate", Date() as CKRecordValue), ("weekday", NSNumber(value: 1)),
            ("monthDay", NSNumber(value: 1)), ("reminderMinutesSinceMidnight", NSNumber(value: -1)),
            ("createdAt", Date() as CKRecordValue), ("isActive", NSNumber(value: true)),
        ]),
        ("CD_ChoreInstance", [
            ("choreId", UUID().uuidString as CKRecordValue), ("dueDate", Date() as CKRecordValue),
            ("choreTitle", "_" as CKRecordValue), ("difficultyRaw", "medium" as CKRecordValue),
            ("timeOfDayRaw", "anytime" as CKRecordValue),
            ("assignedToPartnerA", NSNumber(value: true)), ("pointsAwarded", NSNumber(value: 0)),
        ]),
        ("CD_PointsLedgerEntry", [
            ("id", UUID().uuidString as CKRecordValue), ("earnedByPartnerA", NSNumber(value: true)),
            ("points", NSNumber(value: 0)), ("choreTitle", "_" as CKRecordValue),
            ("isBonus", NSNumber(value: false)), ("earnedAt", Date() as CKRecordValue),
            ("monthKey", "2026-05" as CKRecordValue),
        ]),
        ("CD_NudgeEvent", [
            ("id", UUID().uuidString as CKRecordValue), ("choreInstanceId", UUID().uuidString as CKRecordValue),
            ("choreTitle", "_" as CKRecordValue), ("sentByPartnerA", NSNumber(value: true)),
            ("sentAt", Date() as CKRecordValue), ("isCompletion", NSNumber(value: false)),
        ]),
    ]

    var toDelete: [CKRecord.ID] = []
    for (typeName, fields) in templates {
        let record = CKRecord(recordType: typeName,
                              recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: zoneID))
        for (key, value) in fields { record[key] = value }
        if let saved = try? await db.save(record) {
            toDelete.append(saved.recordID)
            print("⚙️ chores-schema-init: registered \(typeName)")
        } else {
            print("⚙️ chores-schema-init: FAILED to register \(typeName)")
        }
    }

    for id in toDelete { _ = try? await db.deleteRecord(withID: id) }
    _ = try? await db.modifyRecordZones(saving: [], deleting: [zoneID])
    UserDefaults.standard.set(true, forKey: key)
    print("⚙️ chores-schema-init: done. Deploy Schema to Production in CloudKit Dashboard.")
}
