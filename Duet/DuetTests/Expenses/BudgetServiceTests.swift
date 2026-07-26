// Duet/DuetTests/Expenses/BudgetServiceTests.swift
import Testing
import SwiftUI
import Foundation
@testable import Duet

@Suite("BudgetService")
struct BudgetServiceTests {
    let service = BudgetService()

    // MARK: totalSpent

    @Test func totalSpentSumsAllAmounts() {
        let expenses = [makeExpense(amount: 1000), makeExpense(amount: 500), makeExpense(amount: 300)]
        #expect(service.totalSpent(expenses: expenses) == 1800)
    }

    @Test func totalSpentExcludesManuallyDeleted() {
        var deleted = makeExpense(amount: 999)
        deleted.wasManuallyDeleted = true
        let expenses = [makeExpense(amount: 100), deleted]
        #expect(service.totalSpent(expenses: expenses) == 100)
    }

    // MARK: budgetFill

    @Test func budgetFillAt79Percent() {
        #expect(service.budgetFill(spent: 47400, limit: 60000) < 0.8)
    }

    @Test func budgetFillAt80Percent() {
        #expect(service.budgetFill(spent: 48000, limit: 60000) >= 0.8)
        #expect(service.budgetFill(spent: 48000, limit: 60000) < 1.0)
    }

    @Test func budgetFillAt100Percent() {
        #expect(service.budgetFill(spent: 60000, limit: 60000) >= 1.0)
    }

    @Test func budgetFillZeroLimitReturnsZero() {
        #expect(service.budgetFill(spent: 5000, limit: 0) == 0)
    }

    // MARK: statusColor

    @Test func statusColorGreenBelow80() {
        let color = service.statusColor(fill: 0.79)
        #expect(color == .green)
    }

    @Test func statusColorAmberAt80() {
        let color = service.statusColor(fill: 0.80)
        #expect(color == .orange)
    }

    @Test func statusColorRedAt100() {
        let color = service.statusColor(fill: 1.0)
        #expect(color == .red)
    }

    @Test func statusColorNeutralAtZeroFill() {
        let color = service.statusColor(fill: 0)
        #expect(color == Color(.systemGray))
    }

    // MARK: monthWindow

    @Test func monthWindowResetDay1() {
        let may2026 = Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 10))!
        let (start, end) = service.monthWindow(for: may2026, resetDay: 1)
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: start)
        #expect(comps.year == 2026 && comps.month == 5 && comps.day == 1)
        let endComps = Calendar.current.dateComponents([.year, .month, .day], from: end)
        #expect(endComps.year == 2026 && endComps.month == 6 && endComps.day == 1)
    }

    @Test func monthWindowResetDay15() {
        let may2026 = Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 20))!
        let (start, end) = service.monthWindow(for: may2026, resetDay: 15)
        let startComps = Calendar.current.dateComponents([.year, .month, .day], from: start)
        #expect(startComps.year == 2026 && startComps.month == 5 && startComps.day == 15)
        let endComps = Calendar.current.dateComponents([.year, .month, .day], from: end)
        #expect(endComps.year == 2026 && endComps.month == 6 && endComps.day == 15)
    }

    // MARK: unallocated

    @Test func unallocatedPositive() {
        let budget = HouseholdBudget(); budget.totalMonthlyLimit = 60000
        let cats = [makeCat(limit: 20000), makeCat(limit: 15000)]
        #expect(service.unallocated(budget: budget, categories: cats) == 25000)
    }

    @Test func unallocatedNilWhenNoTotalLimit() {
        let budget = HouseholdBudget(); budget.totalMonthlyLimit = 0
        #expect(service.unallocated(budget: budget, categories: []) == nil)
    }

    // MARK: formatted

    @Test func formattedINR() {
        let s = service.formatted(1840, currencyCode: "INR")
        #expect(s.contains("1,840") || s.contains("1840"))
        #expect(s.contains("₹") || s.contains("INR"))
    }

    // MARK: helpers

    private func makeExpense(amount: Double) -> Expense {
        let e = Expense(); e.amount = amount; return e
    }

    private func makeCat(limit: Double) -> ExpenseCategory {
        let c = ExpenseCategory(); c.monthlyLimit = limit; return c
    }
}
