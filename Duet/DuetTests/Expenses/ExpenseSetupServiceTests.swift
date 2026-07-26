// Duet/DuetTests/Expenses/ExpenseSetupServiceTests.swift
import Foundation
import Testing
import SwiftData
@testable import Duet

@MainActor
@Suite("ExpenseSetupService migration", .serialized)
struct ExpenseSetupServiceTests {
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: HouseholdBudget.self, ExpenseCategory.self, Expense.self, RecurringExpense.self,
            configurations: config
        )
    }

    /// Reset the one-time migration flag so each test starts fresh.
    private func resetMigrationFlag() {
        UserDefaults.standard.removeObject(forKey: "expenses.categoryMigration.v2")
    }

    @Test func migrationDeletesEmptySeedArtifacts() async throws {
        resetMigrationFlag()
        let container = try makeContainer()
        let ctx = container.mainContext
        // Simulate old seeded built-in records (ids match BuiltInCategory) with no expenses.
        for builtin in BuiltInCategory.all {
            let cat = ExpenseCategory(id: builtin.id, name: builtin.name, emoji: builtin.emoji)
            ctx.insert(cat)
        }
        try ctx.save()

        await ExpenseSetupService.runMigrationIfNeeded(context: ctx)

        let remaining = try ctx.fetch(FetchDescriptor<ExpenseCategory>())
        #expect(remaining.isEmpty)
    }

    @Test func migrationPreservesSeedCategoriesWithExpenses() async throws {
        resetMigrationFlag()
        let container = try makeContainer()
        let ctx = container.mainContext
        let kept = BuiltInCategory.all[0]
        let cat = ExpenseCategory(id: kept.id, name: kept.name, emoji: kept.emoji)
        ctx.insert(cat)
        let expense = Expense(); expense.categoryID = kept.id; ctx.insert(expense)
        try ctx.save()

        await ExpenseSetupService.runMigrationIfNeeded(context: ctx)

        let remaining = try ctx.fetch(FetchDescriptor<ExpenseCategory>())
        #expect(remaining.contains { $0.id == kept.id })
    }

    @Test func migrationPreservesUserCreatedCategories() async throws {
        resetMigrationFlag()
        let container = try makeContainer()
        let ctx = container.mainContext
        // A custom category with a non-built-in UUID must never be deleted.
        let custom = ExpenseCategory(name: "Pet Care", emoji: "🐾")
        ctx.insert(custom)
        try ctx.save()

        await ExpenseSetupService.runMigrationIfNeeded(context: ctx)

        let remaining = try ctx.fetch(FetchDescriptor<ExpenseCategory>())
        #expect(remaining.contains { $0.id == custom.id })
    }

    @Test func migrationIsIdempotent() async throws {
        resetMigrationFlag()
        let container = try makeContainer()
        let ctx = container.mainContext
        for builtin in BuiltInCategory.all {
            ctx.insert(ExpenseCategory(id: builtin.id, name: builtin.name))
        }
        try ctx.save()

        await ExpenseSetupService.runMigrationIfNeeded(context: ctx)
        // Insert a fresh seed-id record; a second run must NOT delete it (flag set).
        let reseeded = ExpenseCategory(id: BuiltInCategory.all[0].id, name: "EMI")
        ctx.insert(reseeded)
        try ctx.save()

        await ExpenseSetupService.runMigrationIfNeeded(context: ctx)

        let remaining = try ctx.fetch(FetchDescriptor<ExpenseCategory>())
        #expect(remaining.contains { $0.id == reseeded.id })
    }
}
