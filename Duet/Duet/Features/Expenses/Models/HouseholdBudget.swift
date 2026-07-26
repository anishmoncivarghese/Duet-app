// Duet/Duet/Features/Expenses/Models/HouseholdBudget.swift
import Foundation
import SwiftData

@Model final class HouseholdBudget {
    var id: UUID = UUID()
    var totalMonthlyLimit: Double = 0
    var currencyCode: String = "INR"
    var budgetResetDay: Int = 1  // 1–28; day of month when budget window resets
    var createdAt: Date = Date()

    init(
        id: UUID = UUID(),
        totalMonthlyLimit: Double = 0,
        currencyCode: String = "INR",
        budgetResetDay: Int = 1,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.totalMonthlyLimit = totalMonthlyLimit
        self.currencyCode = currencyCode
        self.budgetResetDay = budgetResetDay
        self.createdAt = createdAt
    }

    /// Returns the single household budget, creating it locally if none exists.
    /// The budget is otherwise only ever created via CloudKit sync (`upsertBudget`),
    /// so a device whose budget hasn't synced — e.g. after "Start fresh" purges it —
    /// had a nil budget, which blanked the whole expense list (`ExpenseMonitorView`
    /// guards on it) and made the Total-budget field un-settable (the setter wrote to
    /// a nil optional). Idempotent — reuses the first existing record. Does NOT push
    /// to CloudKit (the edit path does), so it can't spawn duplicate shared records.
    @MainActor
    @discardableResult
    static func ensure(in context: ModelContext) -> HouseholdBudget {
        if let existing = (try? context.fetch(FetchDescriptor<HouseholdBudget>()))?.first {
            return existing
        }
        let budget = HouseholdBudget()
        context.insert(budget)
        try? context.save()
        return budget
    }
}
