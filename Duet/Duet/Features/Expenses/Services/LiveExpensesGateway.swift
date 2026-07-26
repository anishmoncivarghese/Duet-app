// Duet/Duet/Duet/Features/Expenses/Services/LiveExpensesGateway.swift
import CloudKit
import Foundation

final class LiveExpensesGateway: ExpensesGateway, @unchecked Sendable {
    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID

    init(container: CKContainer, zoneID: CKRecordZone.ID, iAmInviter: Bool) {
        self.database = iAmInviter ? container.privateCloudDatabase : container.sharedCloudDatabase
        self.zoneID = zoneID
    }

    private var shareRootRef: CKRecord.Reference {
        CKRecord.Reference(
            recordID: CKRecord.ID(recordName: PairingConstants.pairingShareRootRecordName, zoneID: zoneID),
            action: .none
        )
    }

    // MARK: - Save

    func saveExpense(_ env: ExpenseEnvelope) async throws {
        let recordID = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record = (try? await database.record(for: recordID))
            ?? CKRecord(recordType: "CD_Expense", recordID: recordID)
        record["id"]                 = env.id.uuidString as NSString
        record["title"]              = env.title as NSString
        record["amount"]             = NSNumber(value: env.amount)
        record["date"]               = env.date as NSDate
        record["addedByUserID"]      = env.addedByUserID as NSString
        record["addedByName"]        = env.addedByName as NSString
        record["note"]               = env.note as NSString
        record["recurringSourceID"]  = env.recurringSourceID?.uuidString as NSString?
        record["categoryID"]         = env.categoryID?.uuidString as NSString?
        record["wasManuallyDeleted"] = NSNumber(value: env.wasManuallyDeleted)
        record["createdAt"]          = env.createdAt as NSDate
        record.parent = shareRootRef
        _ = try await database.save(record)
    }

    func deleteExpense(id: UUID) async throws {
        _ = try await database.deleteRecord(withID: CKRecord.ID(recordName: id.uuidString, zoneID: zoneID))
    }

    func saveBudget(_ env: BudgetEnvelope) async throws {
        let recordID = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record = (try? await database.record(for: recordID))
            ?? CKRecord(recordType: "CD_HouseholdBudget", recordID: recordID)
        record["id"]                = env.id.uuidString as NSString
        record["totalMonthlyLimit"] = NSNumber(value: env.totalMonthlyLimit)
        record["currencyCode"]      = env.currencyCode as NSString
        record["budgetResetDay"]    = NSNumber(value: env.budgetResetDay)
        record["createdAt"]         = env.createdAt as NSDate
        record.parent = shareRootRef
        _ = try await database.save(record)
    }

    func saveRecurring(_ env: RecurringExpenseEnvelope) async throws {
        let recordID = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record = (try? await database.record(for: recordID))
            ?? CKRecord(recordType: "CD_RecurringExpense", recordID: recordID)
        record["id"]            = env.id.uuidString as NSString
        record["title"]         = env.title as NSString
        record["amount"]        = NSNumber(value: env.amount)
        record["dayOfMonth"]    = NSNumber(value: env.dayOfMonth)
        record["addedByUserID"] = env.addedByUserID as NSString
        record["addedByName"]   = env.addedByName as NSString
        record["note"]          = env.note as NSString
        record["categoryID"]    = env.categoryID?.uuidString as NSString?
        record["isActive"]      = NSNumber(value: env.isActive)
        record["endDate"]       = env.endDate as NSDate?
        record["createdAt"]     = env.createdAt as NSDate
        record.parent = shareRootRef
        _ = try await database.save(record)
    }

    func deleteRecurring(id: UUID) async throws {
        _ = try await database.deleteRecord(withID: CKRecord.ID(recordName: id.uuidString, zoneID: zoneID))
    }

    // MARK: - fetchChanges

    func fetchChanges(since: Data?) async throws -> ExpenseChangesResult {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var expenses: [ExpenseEnvelope] = []
            var deletedIDs: [UUID] = []
            var budgets: [BudgetEnvelope] = []
            var recurring: [RecurringExpenseEnvelope] = []
            var deletedRecurringIDs: [UUID] = []
            let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration(
                previousServerChangeToken: token, resultsLimit: nil, desiredKeys: nil)
            let op = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [zoneID],
                configurationsByRecordZoneID: [zoneID: config])
            op.recordWasChangedBlock = { _, result in
                guard case .success(let r) = result else { return }
                switch r.recordType {
                case "CD_Expense":
                    if let e = Self.expenseEnvelope(from: r) { expenses.append(e) }
                case "CD_HouseholdBudget":
                    if let b = Self.budgetEnvelope(from: r) { budgets.append(b) }
                case "CD_RecurringExpense":
                    if let rec = Self.recurringEnvelope(from: r) { recurring.append(rec) }
                default: break
                }
            }
            op.recordWithIDWasDeletedBlock = { recordID, recordType in
                guard let id = UUID(uuidString: recordID.recordName) else { return }
                if recordType == "CD_Expense" { deletedIDs.append(id) }
                if recordType == "CD_RecurringExpense" { deletedRecurringIDs.append(id) }
            }
            op.recordZoneFetchResultBlock = { _, result in
                switch result {
                case .success(let outcome):
                    let tok = try? NSKeyedArchiver.archivedData(
                        withRootObject: outcome.serverChangeToken, requiringSecureCoding: true)
                    cont.resume(returning: ExpenseChangesResult(
                        upsertedExpenses: expenses, deletedExpenseIDs: deletedIDs,
                        upsertedBudgets: budgets, upsertedRecurring: recurring,
                        deletedRecurringIDs: deletedRecurringIDs, newToken: tok))
                case .failure(let e): cont.resume(throwing: e)
                }
            }
            op.fetchRecordZoneChangesResultBlock = { _ in }
            database.add(op)
        }
    }

    // MARK: - ensureSubscription

    func ensureSubscription() async throws {
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: "expenses.zone.v1")
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        sub.notificationInfo = info
        do { _ = try await database.save(sub) }
        catch let ck as CKError
            where ck.code == .serverRejectedRequest || ck.code == .permissionFailure { }
    }

    // MARK: - Parsing

    private static func expenseEnvelope(from r: CKRecord) -> ExpenseEnvelope? {
        guard let idStr = r["id"] as? String, let id = UUID(uuidString: idStr),
              let title = r["title"] as? String,
              let amount = (r["amount"] as? NSNumber)?.doubleValue,
              let date = r["date"] as? Date,
              let addedByUserID = r["addedByUserID"] as? String,
              let addedByName = r["addedByName"] as? String,
              let createdAt = r["createdAt"] as? Date
        else { return nil }
        return ExpenseEnvelope(
            id: id, title: title, amount: amount, date: date,
            addedByUserID: addedByUserID, addedByName: addedByName,
            note: r["note"] as? String ?? "",
            recurringSourceID: (r["recurringSourceID"] as? String).flatMap(UUID.init),
            categoryID: (r["categoryID"] as? String).flatMap(UUID.init),
            wasManuallyDeleted: (r["wasManuallyDeleted"] as? NSNumber)?.boolValue ?? false,
            createdAt: createdAt)
    }

    private static func budgetEnvelope(from r: CKRecord) -> BudgetEnvelope? {
        guard let idStr = r["id"] as? String, let id = UUID(uuidString: idStr),
              let limit = (r["totalMonthlyLimit"] as? NSNumber)?.doubleValue,
              let createdAt = r["createdAt"] as? Date
        else { return nil }
        return BudgetEnvelope(
            id: id, totalMonthlyLimit: limit,
            currencyCode: r["currencyCode"] as? String ?? "INR",
            budgetResetDay: (r["budgetResetDay"] as? NSNumber)?.intValue ?? 1,
            createdAt: createdAt)
    }

    private static func recurringEnvelope(from r: CKRecord) -> RecurringExpenseEnvelope? {
        guard let idStr = r["id"] as? String, let id = UUID(uuidString: idStr),
              let title = r["title"] as? String,
              let amount = (r["amount"] as? NSNumber)?.doubleValue,
              let addedByUserID = r["addedByUserID"] as? String,
              let addedByName = r["addedByName"] as? String,
              let createdAt = r["createdAt"] as? Date
        else { return nil }
        return RecurringExpenseEnvelope(
            id: id, title: title, amount: amount,
            dayOfMonth: (r["dayOfMonth"] as? NSNumber)?.intValue ?? 1,
            addedByUserID: addedByUserID, addedByName: addedByName,
            note: r["note"] as? String ?? "",
            categoryID: (r["categoryID"] as? String).flatMap(UUID.init),
            isActive: (r["isActive"] as? NSNumber)?.boolValue ?? true,
            endDate: r["endDate"] as? Date,
            createdAt: createdAt)
    }
}
