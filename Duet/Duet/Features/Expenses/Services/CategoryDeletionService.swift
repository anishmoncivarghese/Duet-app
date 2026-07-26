// Duet/Duet/Features/Expenses/Services/CategoryDeletionService.swift
import Foundation
import SwiftData

/// Explicit category deletion — nullifies categoryID on child Expense records,
/// deletes child RecurringExpense templates, then deletes the category itself.
enum CategoryDeletionService {
    static func delete(_ category: ExpenseCategory, context: ModelContext) {
        let catID = category.id
        // Nullify categoryID on all expenses that reference this category
        let expenses = (try? context.fetch(
            FetchDescriptor<Expense>(predicate: #Predicate { $0.categoryID == catID })
        )) ?? []
        expenses.forEach { $0.categoryID = nil; $0.category = nil }
        // Also nullify via back-reference for expenses that only have the old relationship
        category.expenses?.forEach { $0.categoryID = nil; $0.category = nil }
        // Delete recurring templates that reference this category
        let recurring = (try? context.fetch(
            FetchDescriptor<RecurringExpense>(predicate: #Predicate { $0.categoryID == catID })
        )) ?? []
        recurring.forEach { context.delete($0) }
        category.recurringExpenses?.forEach { context.delete($0) }
        context.delete(category)
    }
}
