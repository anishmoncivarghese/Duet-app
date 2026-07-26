// Duet/Duet/Features/Expenses/Views/ExpenseMonitorHomeTile.swift
import Foundation
import SwiftUI
import SwiftData

struct ExpenseMonitorHomeTile: View {
    @Query private var allExpenses: [Expense]
    @Query(sort: \ExpenseCategory.sortOrder) private var userCategories: [ExpenseCategory]
    @Query private var budgets: [HouseholdBudget]

    private let service = BudgetService()

    private var budget: HouseholdBudget? { budgets.first }
    private var currencyCode: String { budget?.currencyCode ?? "INR" }

    private var allCategories: [CategoryDisplay] {
        var seen = Set<UUID>()
        var result: [CategoryDisplay] = []
        for cat in userCategories {
            seen.insert(cat.id)
            result.append(CategoryDisplay(from: cat))
        }
        for builtin in BuiltInCategory.all where !seen.contains(builtin.id) {
            result.append(CategoryDisplay(from: builtin))
        }
        return result.sorted { $0.sortOrder < $1.sortOrder }
    }

    private var monthExpenses: [Expense] {
        guard let budget else { return [] }
        let (start, end) = service.monthWindow(for: Date(), resetDay: budget.budgetResetDay)
        return allExpenses.filter { $0.date >= start && $0.date < end && !$0.wasManuallyDeleted }
    }

    private var totalSpent: Double { service.totalSpent(expenses: monthExpenses) }
    private var totalLimit: Double { budget?.totalMonthlyLimit ?? 0 }
    private var fill: Double { service.budgetFill(spent: totalSpent, limit: totalLimit) }

    private var overBudgetCategories: [CategoryDisplay] {
        Array(allCategories.filter { cat in
            guard cat.monthlyLimit > 0 else { return false }
            let spent = monthExpenses
                .filter { !$0.wasManuallyDeleted && $0.categoryID == cat.id }
                .reduce(0) { $0 + $1.amount }
            return spent >= cat.monthlyLimit
        }.prefix(2))
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                ringView
                VStack(alignment: .leading, spacing: 4) {
                    Text(Date().formatted(.dateTime.month(.wide).year()))
                        .font(.caption).foregroundStyle(.secondary)
                    if totalLimit > 0 {
                        Text("\(service.formatted(totalSpent, currencyCode: currencyCode)) / \(service.formatted(totalLimit, currencyCode: currencyCode))")
                            .font(DType.subheadline).fontWeight(.semibold)
                    } else {
                        Text(service.formatted(totalSpent, currencyCode: currencyCode))
                            .font(DType.subheadline).fontWeight(.semibold)
                    }
                }
                Spacer()
            }

            if !overBudgetCategories.isEmpty {
                HStack(spacing: 8) {
                    ForEach(overBudgetCategories) { cat in
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.circle.fill")
                            Text("\(cat.emoji) \(cat.name) over")
                        }
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Color.red.opacity(0.1), in: Capsule())
                    }
                    Spacer()
                }
            }
        }
        .padding()
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var ringView: some View {
        ZStack {
            Circle()
                .stroke(Color(.systemGray5), lineWidth: 8)
            if totalLimit > 0 {
                Circle()
                    .trim(from: 0, to: min(fill, 1.0))
                    .stroke(
                        service.statusColor(fill: fill),
                        style: StrokeStyle(lineWidth: 8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut, value: fill)
                Text("\(Int(min(fill, 1.0) * 100))%")
                    .font(.caption2.bold())
                    .foregroundStyle(service.statusColor(fill: fill))
            }
        }
        .frame(width: 64, height: 64)
    }
}
