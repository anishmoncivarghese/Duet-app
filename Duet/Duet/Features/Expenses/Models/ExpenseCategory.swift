// Duet/Duet/Features/Expenses/Models/ExpenseCategory.swift
import Foundation
import SwiftData

@Model final class ExpenseCategory {
    var id: UUID = UUID()
    var name: String = ""
    var emoji: String = "💰"
    var monthlyLimit: Double = 0  // 0 = no per-category cap
    var sortOrder: Int = 0
    var isBuiltIn: Bool = false   // true when this customises a BuiltInCategory entry
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \Expense.category) var expenses: [Expense]?
    @Relationship(deleteRule: .nullify, inverse: \RecurringExpense.category) var recurringExpenses: [RecurringExpense]?

    init(
        id: UUID = UUID(),
        name: String = "",
        emoji: String = "💰",
        monthlyLimit: Double = 0,
        sortOrder: Int = 0,
        isBuiltIn: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.monthlyLimit = monthlyLimit
        self.sortOrder = sortOrder
        self.isBuiltIn = isBuiltIn
        self.createdAt = createdAt
    }
}
