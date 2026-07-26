// Duet/Duet/Features/Expenses/Models/Expense.swift
import Foundation
import SwiftData

@Model final class Expense {
    var id: UUID = UUID()
    var title: String = ""
    var amount: Double = 0
    var date: Date = Date()
    var addedByUserID: String = ""  // set by coordinator before insert; never persisted empty in production
    var addedByName: String = ""
    var note: String = ""  // v2: encrypt with SensitiveString
    var recurringSourceID: UUID? = nil
    var wasManuallyDeleted: Bool = false
    var createdAt: Date = Date()

    // categoryID mirrors the @Relationship below for CloudKit-free lookup.
    // Both are maintained together; categoryID is used by views and queries.
    var categoryID: UUID? = nil
    @Relationship(deleteRule: .nullify) var category: ExpenseCategory? = nil

    init(
        id: UUID = UUID(),
        title: String = "",
        amount: Double = 0,
        date: Date = Date(),
        addedByUserID: String = "",
        addedByName: String = "",
        note: String = "",
        recurringSourceID: UUID? = nil,
        wasManuallyDeleted: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.date = date
        self.addedByUserID = addedByUserID
        self.addedByName = addedByName
        self.note = note
        self.recurringSourceID = recurringSourceID
        self.wasManuallyDeleted = wasManuallyDeleted
        self.createdAt = createdAt
    }
}
