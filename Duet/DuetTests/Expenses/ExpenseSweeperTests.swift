// Duet/DuetTests/Expenses/ExpenseSweeperTests.swift
import Testing
import SwiftData
import Foundation
@testable import Duet

@MainActor
@Suite("ExpenseSweeper")
struct ExpenseSweeperTests {
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: HouseholdBudget.self, ExpenseCategory.self, Expense.self, RecurringExpense.self,
            configurations: config
        )
    }

    @Test func insertsExpenseForActiveTemplate() async throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let template = RecurringExpense()
        template.title = "Car EMI"
        template.amount = 12000
        template.dayOfMonth = 5
        template.isActive = true
        ctx.insert(template)
        try ctx.save()

        try await ExpenseSweeper.runSweep(context: ctx)

        let expenses = try ctx.fetch(FetchDescriptor<Expense>())
        #expect(expenses.count == 1)
        #expect(expenses[0].title == "Car EMI")
        #expect(expenses[0].recurringSourceID == template.id)
    }

    @Test func sweepIsIdempotent() async throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let template = RecurringExpense()
        template.title = "Rent"
        template.amount = 25000
        template.isActive = true
        ctx.insert(template)
        try ctx.save()

        try await ExpenseSweeper.runSweep(context: ctx)
        try await ExpenseSweeper.runSweep(context: ctx)

        let expenses = try ctx.fetch(FetchDescriptor<Expense>())
        #expect(expenses.count == 1)
    }

    @Test func skipsManuallyDeletedExpense() async throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let template = RecurringExpense()
        template.isActive = true
        ctx.insert(template)
        try ctx.save()

        let yearMonth = ExpenseSweeper.currentYearMonth()
        let stableID = ExpenseSweeper.generatedID(templateID: template.id, yearMonth: yearMonth)
        let deleted = Expense()
        deleted.id = stableID
        deleted.wasManuallyDeleted = true
        deleted.recurringSourceID = template.id
        ctx.insert(deleted)
        try ctx.save()

        try await ExpenseSweeper.runSweep(context: ctx)

        let expenses = try ctx.fetch(FetchDescriptor<Expense>())
        #expect(expenses.count == 1)  // still just the deleted sentinel, not re-created
    }

    @Test func skipsInactiveTemplate() async throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let template = RecurringExpense()
        template.isActive = false
        ctx.insert(template)
        try ctx.save()

        try await ExpenseSweeper.runSweep(context: ctx)

        let expenses = try ctx.fetch(FetchDescriptor<Expense>())
        #expect(expenses.isEmpty)
    }

    @Test func skipsTemplateAfterEndDate() async throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let template = RecurringExpense()
        template.isActive = true
        template.endDate = Calendar.current.date(byAdding: .month, value: -1, to: Date())!
        ctx.insert(template)
        try ctx.save()

        try await ExpenseSweeper.runSweep(context: ctx)

        let expenses = try ctx.fetch(FetchDescriptor<Expense>())
        #expect(expenses.isEmpty)
    }

    @Test func deterministicIDIsStable() {
        let id = UUID()
        let ym = "2026-05"
        let first = ExpenseSweeper.generatedID(templateID: id, yearMonth: ym)
        let second = ExpenseSweeper.generatedID(templateID: id, yearMonth: ym)
        #expect(first == second)
    }

    @Test func deterministicIDDiffersPerMonth() {
        let id = UUID()
        let may = ExpenseSweeper.generatedID(templateID: id, yearMonth: "2026-05")
        let june = ExpenseSweeper.generatedID(templateID: id, yearMonth: "2026-06")
        #expect(may != june)
    }
}
