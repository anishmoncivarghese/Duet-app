// Duet/DuetTests/Expenses/ExpenseModelsTests.swift
import Testing
import SwiftData
@testable import Duet

@Suite("Expense models")
@MainActor
struct ExpenseModelsTests {
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: HouseholdBudget.self, ExpenseCategory.self, Expense.self, RecurringExpense.self,
            configurations: config
        )
    }

    @Test func householdBudgetDefaults() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let budget = HouseholdBudget()
        ctx.insert(budget)
        try ctx.save()
        #expect(budget.totalMonthlyLimit == 0)
        #expect(budget.currencyCode == "INR")
        #expect(budget.budgetResetDay == 1)
    }

    @Test func expenseCategoryLink() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let cat = ExpenseCategory()
        cat.name = "Groceries"
        cat.emoji = "🛒"
        let expense = Expense()
        expense.title = "BigBasket"
        expense.amount = 1200
        expense.categoryID = cat.id
        ctx.insert(cat)
        ctx.insert(expense)
        try ctx.save()
        #expect(expense.categoryID == cat.id)
    }

    @Test func expenseDefaults() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let e = Expense()
        ctx.insert(e)
        try ctx.save()
        #expect(e.wasManuallyDeleted == false)
        #expect(e.recurringSourceID == nil)
        #expect(e.addedByUserID == "")
    }

    @Test func recurringExpenseDefaults() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let r = RecurringExpense()
        ctx.insert(r)
        try ctx.save()
        #expect(r.dayOfMonth == 1)
        #expect(r.isActive == true)
        #expect(r.endDate == nil)
    }

    @Test func recurringExpenseCategoryLink() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let cat = ExpenseCategory()
        cat.name = "EMI"
        let template = RecurringExpense()
        template.title = "Car EMI"
        template.amount = 12000
        template.categoryID = cat.id
        ctx.insert(cat)
        ctx.insert(template)
        try ctx.save()
        #expect(template.categoryID == cat.id)
    }
}
