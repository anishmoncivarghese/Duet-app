// Duet/DuetTests/Expenses/RecurringToggleTests.swift
import Foundation
import SwiftData
import Testing
@testable import Duet

@MainActor
@Suite("Recurring toggle in AddExpenseSheet")
struct RecurringToggleTests {
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: HouseholdBudget.self, ExpenseCategory.self, Expense.self, RecurringExpense.self,
            configurations: config
        )
    }

    @Test func savingWithRecurringOffCreatesSingleExpense() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let saver = ExpenseSaveAction(context: ctx, currentUserID: "user1", currentUserName: "Anish")

        saver.save(title: "BigBasket", amount: 1840, date: Date(),
                   categoryID: nil, note: "", isRecurring: false,
                   recurringDay: 1, recurringEndDate: nil)

        let expenses = try ctx.fetch(FetchDescriptor<Expense>())
        let templates = try ctx.fetch(FetchDescriptor<RecurringExpense>())
        #expect(expenses.count == 1)
        #expect(templates.isEmpty)
    }

    @Test func savingWithRecurringOnCreatesBothTemplateAndInstance() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let saver = ExpenseSaveAction(context: ctx, currentUserID: "user1", currentUserName: "Anish")

        saver.save(title: "Car EMI", amount: 12000, date: Date(),
                   categoryID: nil, note: "", isRecurring: true,
                   recurringDay: 5, recurringEndDate: nil)

        let expenses = try ctx.fetch(FetchDescriptor<Expense>())
        let templates = try ctx.fetch(FetchDescriptor<RecurringExpense>())
        #expect(expenses.count == 1)
        #expect(templates.count == 1)
        #expect(expenses[0].recurringSourceID == templates[0].id)
    }

    @Test func recurringInstanceHasCorrectID() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let saver = ExpenseSaveAction(context: ctx, currentUserID: "user1", currentUserName: "Anish")

        saver.save(title: "Rent", amount: 25000, date: Date(),
                   categoryID: nil, note: "", isRecurring: true,
                   recurringDay: 1, recurringEndDate: nil)

        let templates = try ctx.fetch(FetchDescriptor<RecurringExpense>())
        let expenses = try ctx.fetch(FetchDescriptor<Expense>())
        let yearMonth = ExpenseSweeper.currentYearMonth()
        let expectedID = ExpenseSweeper.generatedID(templateID: templates[0].id, yearMonth: yearMonth)
        #expect(expenses[0].id == expectedID)
    }
}
