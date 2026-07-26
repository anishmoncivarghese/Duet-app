// Duet/Duet/Duet/Features/Expenses/Services/ExpensesCoordinator.swift
import CloudKit
import Foundation
import OSLog
import SwiftData

@MainActor
@Observable
final class ExpensesCoordinator {
    private let gateway: ExpensesGateway
    private let modelContext: ModelContext
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "expenses")
    private var changeTokenKey = "duet.expenses.changeToken.v1"

    var error: Error?

    init(modelContext: ModelContext, gateway: ExpensesGateway) {
        self.modelContext = modelContext
        self.gateway = gateway
    }

    func ensureSubscription() async {
        try? await gateway.ensureSubscription()
    }

    // MARK: - Push

    func saveExpense(_ expense: Expense) async {
        do {
            try await gateway.saveExpense(envelope(for: expense))
        } catch {
            self.error = error
            logger.error("saveExpense failed: \(error, privacy: .public)")
        }
    }

    func deleteExpense(_ expense: Expense) async {
        expense.wasManuallyDeleted = true
        try? modelContext.save()
        try? await gateway.saveExpense(envelope(for: expense))
    }

    func saveBudget(_ budget: HouseholdBudget) async {
        try? await gateway.saveBudget(envelope(for: budget))
    }

    func saveRecurring(_ template: RecurringExpense) async {
        try? await gateway.saveRecurring(envelope(for: template))
    }

    func deleteRecurring(_ template: RecurringExpense) async {
        let id = template.id
        try? await gateway.deleteRecurring(id: id)
    }

    // MARK: - Pull

    func handleIncomingZoneChange() async {
        let tokenData = UserDefaults.standard.data(forKey: changeTokenKey)
        do {
            let result = try await gateway.fetchChanges(since: tokenData)
            for env in result.upsertedExpenses { try upsertExpense(from: env) }
            for id in result.deletedExpenseIDs { markDeleted(id: id) }
            for env in result.upsertedBudgets { try upsertBudget(from: env) }
            for env in result.upsertedRecurring { try upsertRecurring(from: env) }
            for id in result.deletedRecurringIDs { deleteLocalRecurring(id: id) }
            if let newToken = result.newToken {
                UserDefaults.standard.set(newToken, forKey: changeTokenKey)
            }
            // If new recurring templates arrived, generate their instances now so the
            // receiving phone shows current/future months without waiting for the BG sweeper.
            if !result.upsertedRecurring.isEmpty {
                try? await ExpenseSweeper.runSweep(context: modelContext)
            }
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            UserDefaults.standard.removeObject(forKey: changeTokenKey)
            await handleIncomingZoneChange()
        } catch {
            self.error = error
            logger.error("expenses handleIncomingZoneChange failed: \(error, privacy: .public)")
        }
    }

    // MARK: - Upsert helpers

    private func upsertExpense(from env: ExpenseEnvelope) throws {
        guard !env.wasManuallyDeleted else { markDeleted(id: env.id); return }
        let id = env.id
        let existing = (try? modelContext.fetch(
            FetchDescriptor<Expense>(predicate: #Predicate { $0.id == id })
        ))?.first
        let e = existing ?? {
            let new = Expense(); modelContext.insert(new); return new
        }()
        e.id = env.id
        e.title = env.title
        e.amount = env.amount
        e.date = env.date
        e.addedByUserID = env.addedByUserID
        e.addedByName = env.addedByName
        e.note = env.note
        e.recurringSourceID = env.recurringSourceID
        e.categoryID = env.categoryID
        e.wasManuallyDeleted = false
        e.createdAt = env.createdAt
        try modelContext.save()
    }

    private func markDeleted(id: UUID) {
        if let e = (try? modelContext.fetch(
            FetchDescriptor<Expense>(predicate: #Predicate { $0.id == id })
        ))?.first {
            e.wasManuallyDeleted = true
            try? modelContext.save()
        }
    }

    private func upsertBudget(from env: BudgetEnvelope) throws {
        let existing = (try? modelContext.fetch(FetchDescriptor<HouseholdBudget>()))?.first
        let b = existing ?? {
            let new = HouseholdBudget(); modelContext.insert(new); return new
        }()
        b.id = env.id
        b.totalMonthlyLimit = env.totalMonthlyLimit
        b.currencyCode = env.currencyCode
        b.budgetResetDay = env.budgetResetDay
        try modelContext.save()
    }

    private func upsertRecurring(from env: RecurringExpenseEnvelope) throws {
        let id = env.id
        let existing = (try? modelContext.fetch(
            FetchDescriptor<RecurringExpense>(predicate: #Predicate { $0.id == id })
        ))?.first
        let t = existing ?? {
            let new = RecurringExpense(); modelContext.insert(new); return new
        }()
        t.id = env.id
        t.title = env.title
        t.amount = env.amount
        t.dayOfMonth = env.dayOfMonth
        t.addedByUserID = env.addedByUserID
        t.addedByName = env.addedByName
        t.note = env.note
        t.categoryID = env.categoryID
        t.isActive = env.isActive
        t.endDate = env.endDate
        t.createdAt = env.createdAt
        try modelContext.save()
    }

    private func deleteLocalRecurring(id: UUID) {
        if let t = (try? modelContext.fetch(
            FetchDescriptor<RecurringExpense>(predicate: #Predicate { $0.id == id })
        ))?.first {
            modelContext.delete(t)
            try? modelContext.save()
        }
    }

    // MARK: - Envelopes

    private func envelope(for e: Expense) -> ExpenseEnvelope {
        ExpenseEnvelope(id: e.id, title: e.title, amount: e.amount, date: e.date,
                        addedByUserID: e.addedByUserID, addedByName: e.addedByName,
                        note: e.note, recurringSourceID: e.recurringSourceID,
                        categoryID: e.categoryID, wasManuallyDeleted: e.wasManuallyDeleted,
                        createdAt: e.createdAt)
    }

    private func envelope(for b: HouseholdBudget) -> BudgetEnvelope {
        BudgetEnvelope(id: b.id, totalMonthlyLimit: b.totalMonthlyLimit,
                       currencyCode: b.currencyCode, budgetResetDay: b.budgetResetDay,
                       createdAt: b.createdAt)
    }

    private func envelope(for t: RecurringExpense) -> RecurringExpenseEnvelope {
        RecurringExpenseEnvelope(id: t.id, title: t.title, amount: t.amount,
                                 dayOfMonth: t.dayOfMonth, addedByUserID: t.addedByUserID,
                                 addedByName: t.addedByName, note: t.note,
                                 categoryID: t.categoryID, isActive: t.isActive,
                                 endDate: t.endDate, createdAt: t.createdAt)
    }

    // MARK: - Solo backfill

    /// One-time solo→paired backfill: pushes expenses, budget, and recurring templates.
    /// Idempotent; manually-deleted expenses push too so the tombstone flag propagates.
    func soloBackfill() async -> Bool {
        var ok = true
        for expense in (try? modelContext.fetch(FetchDescriptor<Expense>())) ?? [] {
            do { try await gateway.saveExpense(envelope(for: expense)) } catch { ok = false }
        }
        for budget in (try? modelContext.fetch(FetchDescriptor<HouseholdBudget>())) ?? [] {
            do { try await gateway.saveBudget(envelope(for: budget)) } catch { ok = false }
        }
        for template in (try? modelContext.fetch(FetchDescriptor<RecurringExpense>())) ?? [] {
            do { try await gateway.saveRecurring(envelope(for: template)) } catch { ok = false }
        }
        return ok
    }
}
