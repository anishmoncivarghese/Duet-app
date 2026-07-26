// Duet/Duet/Duet/Features/Expenses/Services/ExpenseSetupService.swift
import CoreData
import Foundation
import OSLog
import SwiftData

enum ExpenseSetupService {
    private static let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "expenses")
    private static let migrationKey = "expenses.categoryMigration.v2"

    /// One-time migration: deletes all ExpenseCategory records that were
    /// auto-seeded in previous builds. Built-in categories are now static Swift
    /// data (BuiltInCategory) and are never stored in SwiftData or CloudKit.
    /// User-created and user-customised categories are preserved (isBuiltIn flag
    /// distinguishes them, but since we never set isBuiltIn=true before this
    /// migration runs, all existing records are safe to delete as seed artifacts).
    @MainActor
    static func runMigrationIfNeeded(context: ModelContext) async {
        guard !UserDefaults.standard.bool(forKey: migrationKey) else { return }
        let all = (try? context.fetch(FetchDescriptor<ExpenseCategory>())) ?? []
        // Delete every category that is a built-in seed artifact (id matches a
        // BuiltInCategory AND has no expenses referencing it). We check via
        // categoryID on Expense rather than the removed @Relationship.
        let expensesByCategoryID: [UUID: Int] = {
            let expenses = (try? context.fetch(FetchDescriptor<Expense>())) ?? []
            return Dictionary(grouping: expenses, by: { $0.categoryID ?? UUID() })
                .mapValues { $0.count }
        }()
        var deleted = 0
        for cat in all {
            let isBuiltInSeed = BuiltInCategory.allIDs.contains(cat.id)
            let hasExpenses = (expensesByCategoryID[cat.id] ?? 0) > 0
            if isBuiltInSeed && !hasExpenses {
                context.delete(cat)
                deleted += 1
            }
        }
        // Populate categoryID from old @Relationship for existing expenses that
        // were saved before this field existed (additive schema change).
        let allExpenses = (try? context.fetch(FetchDescriptor<Expense>())) ?? []
        var migrated = 0
        for expense in allExpenses where expense.categoryID == nil {
            if let catID = expense.category?.id {
                expense.categoryID = catID
                migrated += 1
            }
        }
        let allRecurring = (try? context.fetch(FetchDescriptor<RecurringExpense>())) ?? []
        for template in allRecurring where template.categoryID == nil {
            if let catID = template.category?.id {
                template.categoryID = catID
                migrated += 1
            }
        }

        if deleted > 0 || migrated > 0 {
            try? context.save()
            logger.info("expenses migration v2: deleted \(deleted) seeded categories, migrated \(migrated) categoryID fields")
        }
        UserDefaults.standard.set(true, forKey: migrationKey)
    }
}
