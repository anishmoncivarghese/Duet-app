// Duet/Duet/Duet/Features/Expenses/Services/ExpensesGateway.swift
import Foundation

struct ExpenseEnvelope: Sendable {
    let id: UUID
    let title: String
    let amount: Double
    let date: Date
    let addedByUserID: String
    let addedByName: String
    let note: String
    let recurringSourceID: UUID?
    let categoryID: UUID?
    let wasManuallyDeleted: Bool
    let createdAt: Date
}

struct BudgetEnvelope: Sendable {
    let id: UUID
    let totalMonthlyLimit: Double
    let currencyCode: String
    let budgetResetDay: Int
    let createdAt: Date
}

struct RecurringExpenseEnvelope: Sendable {
    let id: UUID
    let title: String
    let amount: Double
    let dayOfMonth: Int
    let addedByUserID: String
    let addedByName: String
    let note: String
    let categoryID: UUID?
    let isActive: Bool
    let endDate: Date?
    let createdAt: Date
}

struct ExpenseChangesResult: Sendable {
    let upsertedExpenses: [ExpenseEnvelope]
    let deletedExpenseIDs: [UUID]
    let upsertedBudgets: [BudgetEnvelope]
    let upsertedRecurring: [RecurringExpenseEnvelope]
    let deletedRecurringIDs: [UUID]
    let newToken: Data?
}

protocol ExpensesGateway: Sendable {
    func saveExpense(_ env: ExpenseEnvelope) async throws
    func deleteExpense(id: UUID) async throws
    func saveBudget(_ env: BudgetEnvelope) async throws
    func saveRecurring(_ env: RecurringExpenseEnvelope) async throws
    func deleteRecurring(id: UUID) async throws
    func fetchChanges(since: Data?) async throws -> ExpenseChangesResult
    func ensureSubscription() async throws
}
