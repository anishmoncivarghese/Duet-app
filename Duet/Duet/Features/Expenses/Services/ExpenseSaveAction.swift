// Duet/Duet/Features/Expenses/Services/ExpenseSaveAction.swift
import Foundation
import SwiftData

/// Extracted save logic for AddExpenseSheet — testable without SwiftUI.
struct ExpenseSaveAction {
    let context: ModelContext
    let currentUserID: String
    let currentUserName: String
    var coordinator: ExpensesCoordinator?

    func save(
        title: String,
        amount: Double,
        date: Date,
        categoryID: UUID?,
        note: String,
        isRecurring: Bool,
        recurringDay: Int,
        recurringEndDate: Date?
    ) {
        let expenseToSync: Expense
        var templateToSync: RecurringExpense?
        if isRecurring {
            let template = RecurringExpense()
            template.title = title
            template.amount = amount
            template.dayOfMonth = recurringDay
            template.addedByUserID = currentUserID
            template.addedByName = currentUserName
            template.note = note
            template.endDate = recurringEndDate
            template.categoryID = categoryID
            context.insert(template)
            try? context.save()
            templateToSync = template

            let yearMonth = ExpenseSweeper.currentYearMonth()
            let expense = Expense()
            expense.id = ExpenseSweeper.generatedID(templateID: template.id, yearMonth: yearMonth)
            expense.title = title
            expense.amount = amount
            expense.date = date
            expense.addedByUserID = currentUserID
            expense.addedByName = currentUserName
            expense.note = note
            expense.categoryID = categoryID
            expense.recurringSourceID = template.id
            context.insert(expense)
            expenseToSync = expense
        } else {
            let expense = Expense()
            expense.title = title
            expense.amount = amount
            expense.date = date
            expense.addedByUserID = currentUserID
            expense.addedByName = currentUserName
            expense.note = note
            expense.categoryID = categoryID
            context.insert(expense)
            expenseToSync = expense
        }
        try? context.save()
        // Push to shared zone so partner sees the expense (and recurring template) immediately.
        Task {
            if let t = templateToSync { await coordinator?.saveRecurring(t) }
            await coordinator?.saveExpense(expenseToSync)
        }
    }
}
