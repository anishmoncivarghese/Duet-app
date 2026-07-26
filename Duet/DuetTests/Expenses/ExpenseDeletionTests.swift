// Duet/DuetTests/Expenses/ExpenseDeletionTests.swift
import Testing
import SwiftData
import Foundation
@testable import Duet

@MainActor
@Suite("Category deletion")
struct ExpenseDeletionTests {
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: HouseholdBudget.self, ExpenseCategory.self, Expense.self, RecurringExpense.self,
            configurations: config
        )
    }

    @Test func deletingCategoryNullifiesExpenseCategory() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let cat = ExpenseCategory(); cat.name = "EMI"; ctx.insert(cat)
        let expense = Expense(); expense.categoryID = cat.id; ctx.insert(expense)
        try ctx.save()

        CategoryDeletionService.delete(cat, context: ctx)

        let expenses = try ctx.fetch(FetchDescriptor<Expense>())
        #expect(expenses[0].categoryID == nil)
    }

    @Test func deletingCategoryDeletesRecurringTemplates() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let cat = ExpenseCategory(); cat.name = "EMI"; ctx.insert(cat)
        let template = RecurringExpense(); template.categoryID = cat.id; ctx.insert(template)
        try ctx.save()

        CategoryDeletionService.delete(cat, context: ctx)

        let templates = try ctx.fetch(FetchDescriptor<RecurringExpense>())
        #expect(templates.isEmpty)
    }

    @Test func deletingCategoryDeletesItself() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let cat = ExpenseCategory(); ctx.insert(cat)
        try ctx.save()

        CategoryDeletionService.delete(cat, context: ctx)

        let cats = try ctx.fetch(FetchDescriptor<ExpenseCategory>())
        #expect(cats.isEmpty)
    }
}
