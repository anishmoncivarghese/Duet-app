// Duet/Duet/Features/Expenses/Models/RecurringExpense.swift
import Foundation
import SwiftData

@Model final class RecurringExpense {
    var id: UUID = UUID()
    var title: String = ""
    var amount: Double = 0
    var dayOfMonth: Int = 1
    var addedByUserID: String = ""
    var addedByName: String = ""
    var note: String = ""
    var isActive: Bool = true
    var endDate: Date? = nil
    var createdAt: Date = Date()  // also serves as effective start; sweeper only generates for current month onward

    var categoryID: UUID? = nil
    @Relationship(deleteRule: .nullify) var category: ExpenseCategory? = nil

    init(
        id: UUID = UUID(),
        title: String = "",
        amount: Double = 0,
        dayOfMonth: Int = 1,
        addedByUserID: String = "",
        addedByName: String = "",
        note: String = "",
        isActive: Bool = true,
        endDate: Date? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.dayOfMonth = dayOfMonth
        self.addedByUserID = addedByUserID
        self.addedByName = addedByName
        self.note = note
        self.isActive = isActive
        self.endDate = endDate
        self.createdAt = createdAt
    }
}
