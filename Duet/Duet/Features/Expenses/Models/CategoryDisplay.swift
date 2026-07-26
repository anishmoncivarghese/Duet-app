// Duet/Duet/Duet/Features/Expenses/Models/CategoryDisplay.swift
import Foundation

/// Unified view-layer representation of an expense category.
/// Created by CategoryResolver from either BuiltInCategory (static) or
/// ExpenseCategory (SwiftData, CloudKit-synced). Views always work with
/// CategoryDisplay so they don't need to know whether a category is built-in.
struct CategoryDisplay: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let emoji: String
    let sortOrder: Int
    let monthlyLimit: Double
    /// True if this came from BuiltInCategory and has no user customisation.
    let isBuiltIn: Bool

    init(from builtin: BuiltInCategory) {
        self.id = builtin.id
        self.name = builtin.name
        self.emoji = builtin.emoji
        self.sortOrder = builtin.sortOrder
        self.monthlyLimit = 0
        self.isBuiltIn = true
    }

    init(from category: ExpenseCategory) {
        self.id = category.id
        self.name = category.name
        self.emoji = category.emoji
        self.sortOrder = category.sortOrder
        self.monthlyLimit = category.monthlyLimit
        self.isBuiltIn = false
    }
}
