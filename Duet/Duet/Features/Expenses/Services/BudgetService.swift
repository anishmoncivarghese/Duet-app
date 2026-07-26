// Duet/Duet/Features/Expenses/Services/BudgetService.swift
import Foundation
import SwiftUI

struct BudgetService {

    func totalSpent(expenses: [Expense]) -> Double {
        expenses.filter { !$0.wasManuallyDeleted }.reduce(0) { $0 + $1.amount }
    }

    func spent(in category: ExpenseCategory, expenses: [Expense]) -> Double {
        expenses.filter { !$0.wasManuallyDeleted && $0.categoryID == category.id }
                .reduce(0) { $0 + $1.amount }
    }

    /// Returns 0.0–N. Display should clamp to 1.0; raw value used for over-budget detection.
    func budgetFill(spent: Double, limit: Double) -> Double {
        guard limit > 0 else { return 0 }
        return spent / limit
    }

    /// Green < 0.8, amber 0.8–<1.0, red ≥ 1.0. Grey when fill == 0 (no limit set).
    func statusColor(fill: Double) -> Color {
        if fill == 0 { return Color(.systemGray) }
        if fill >= 1.0 { return .red }
        if fill >= 0.8 { return .orange }
        return .green
    }

    /// Unallocated = totalMonthlyLimit − sum of category limits. Nil when no total limit set.
    func unallocated(budget: HouseholdBudget, categories: [ExpenseCategory]) -> Double? {
        guard budget.totalMonthlyLimit > 0 else { return nil }
        let allocated = categories.reduce(0) { $0 + $1.monthlyLimit }
        return budget.totalMonthlyLimit - allocated
    }

    /// Format an amount for display using the household currency code (e.g. "₹1,840").
    func formatted(_ amount: Double, currencyCode: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: amount)) ?? "\(currencyCode) \(Int(amount))"
    }

    /// Returns [start, end) window for the display month, respecting budgetResetDay.
    /// E.g. resetDay=15: May window is May 15 00:00 → June 15 00:00.
    func monthWindow(for displayMonth: Date, resetDay: Int) -> (start: Date, end: Date) {
        var cal = Calendar.current
        cal.timeZone = TimeZone.current
        let comps = cal.dateComponents([.year, .month], from: displayMonth)
        let clampedDay = min(resetDay, 28)  // 28 = shortest month (February)
        let startComps = DateComponents(year: comps.year, month: comps.month, day: clampedDay)
        let start = cal.date(from: startComps)!
        let end = cal.date(byAdding: .month, value: 1, to: start)!
        return (start, end)
    }
}
