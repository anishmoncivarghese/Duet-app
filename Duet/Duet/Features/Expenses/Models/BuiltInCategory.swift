// Duet/Duet/Duet/Features/Expenses/Models/BuiltInCategory.swift
import Foundation

/// Static catalog of built-in expense categories.
/// These are never stored in SwiftData and never uploaded to CloudKit.
/// A user can "customise" a built-in by creating an ExpenseCategory with the
/// same UUID (isBuiltIn = true); that customised record syncs to their partner.
struct BuiltInCategory: Identifiable, Sendable {
    let id: UUID
    let name: String
    let emoji: String
    let sortOrder: Int

    static let all: [BuiltInCategory] = [
        BuiltInCategory(id: UUID(uuidString: "11111111-0000-0000-0000-000000000000")!, name: "EMI",          emoji: "🏠", sortOrder: 0),
        BuiltInCategory(id: UUID(uuidString: "11111111-0000-0000-0000-000000000001")!, name: "Groceries",    emoji: "🛒", sortOrder: 1),
        BuiltInCategory(id: UUID(uuidString: "11111111-0000-0000-0000-000000000002")!, name: "Food & Dining",emoji: "🍽️", sortOrder: 2),
        BuiltInCategory(id: UUID(uuidString: "11111111-0000-0000-0000-000000000003")!, name: "Fuel",         emoji: "⛽", sortOrder: 3),
        BuiltInCategory(id: UUID(uuidString: "11111111-0000-0000-0000-000000000004")!, name: "Entertainment",emoji: "🎬", sortOrder: 4),
        BuiltInCategory(id: UUID(uuidString: "11111111-0000-0000-0000-000000000005")!, name: "Health",       emoji: "🏥", sortOrder: 5),
        BuiltInCategory(id: UUID(uuidString: "11111111-0000-0000-0000-000000000006")!, name: "Shopping",     emoji: "🛍️", sortOrder: 6),
        BuiltInCategory(id: UUID(uuidString: "11111111-0000-0000-0000-000000000007")!, name: "Utilities",    emoji: "💡", sortOrder: 7),
        BuiltInCategory(id: UUID(uuidString: "11111111-0000-0000-0000-000000000008")!, name: "Travel",       emoji: "✈️", sortOrder: 8),
        BuiltInCategory(id: UUID(uuidString: "11111111-0000-0000-0000-000000000009")!, name: "Other",        emoji: "📦", sortOrder: 9),
    ]

    static func find(id: UUID) -> BuiltInCategory? {
        all.first { $0.id == id }
    }

    static let allIDs: Set<UUID> = Set(all.map(\.id))
}
