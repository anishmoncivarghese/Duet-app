// Duet/Duet/Features/Expenses/Views/ExpenseCategoryRow.swift
import SwiftData
import SwiftUI

/// Accordion row that shows a category header and optionally its transactions.
struct ExpenseCategoryRow: View {
    let category: CategoryDisplay?       // nil = "Uncategorised" bucket
    let expenses: [Expense]              // pre-filtered to the display month
    let budget: HouseholdBudget
    let currentUserID: String
    @Binding var isExpanded: Bool

    @Environment(\.modelContext) private var modelContext
    @Environment(ExpensesCoordinator.self) private var expensesCoordinator: ExpensesCoordinator?
    private let service = BudgetService()

    // Deterministic palette for initials avatar background
    private let avatarPalette: [Color] = [
        .blue, .purple, .pink, .orange, .teal, .indigo, .mint, .cyan
    ]

    private var categoryName: String {
        category?.name ?? "Uncategorised"
    }

    private var categoryEmoji: String {
        category?.emoji ?? "📂"
    }

    private var monthlyLimit: Double {
        category?.monthlyLimit ?? 0
    }

    /// Expenses belonging to this bucket (not deleted).
    private var activeExpenses: [Expense] {
        expenses.filter { !$0.wasManuallyDeleted }
    }

    private var spent: Double {
        activeExpenses.reduce(0) { $0 + $1.amount }
    }

    private var fill: Double {
        service.budgetFill(spent: spent, limit: monthlyLimit)
    }

    private var isOverBudget: Bool {
        monthlyLimit > 0 && spent > monthlyLimit
    }

    private var amountColor: Color {
        isOverBudget ? .red : DColor.Text.primary
    }

    private func avatarColor(for name: String) -> Color {
        let hash = abs(name.utf8.reduce(0) { $0 &+ Int($1) })
        return avatarPalette[hash % avatarPalette.count]
    }

    var body: some View {
        VStack(spacing: 0) {
            // MARK: Header row
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: DSpacing.m) {
                    CategoryIconBadge(display: category, size: 44)

                    VStack(alignment: .leading, spacing: DSpacing.xxs) {
                        Text(categoryName)
                            .font(DType.headline)
                            .foregroundStyle(DColor.Text.primary)
                        Text("\(activeExpenses.count) transaction\(activeExpenses.count == 1 ? "" : "s")")
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: DSpacing.xxs) {
                        Text(service.formatted(spent, currencyCode: budget.currencyCode))
                            .font(DType.numericBody)
                            .foregroundStyle(amountColor)

                        if monthlyLimit > 0 {
                            Text("of \(service.formatted(monthlyLimit, currencyCode: budget.currencyCode))")
                                .font(DType.caption)
                                .foregroundStyle(DColor.Text.secondary)
                        }
                    }

                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DColor.Text.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .animation(.easeInOut(duration: 0.2), value: isExpanded)
                }
                .padding(.vertical, DSpacing.m)
                .padding(.horizontal, DSpacing.l)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Mini progress bar (only when a limit is set)
            if monthlyLimit > 0 {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: DRadius.pill)
                            .fill(Color(.systemGray5))
                            .frame(height: 4)
                        RoundedRectangle(cornerRadius: DRadius.pill)
                            .fill(service.statusColor(fill: fill))
                            .frame(width: geo.size.width * min(fill, 1.0), height: 4)
                            .animation(.easeInOut, value: fill)
                    }
                }
                .frame(height: 4)
                .padding(.horizontal, DSpacing.l)
                .padding(.bottom, DSpacing.s)
            }

            // MARK: Expanded transaction rows
            // Nested under the category on a slightly inset, elevated surface so the
            // transactions visually "belong" to the category above (rather than reading
            // as more rows at the same level).
            if isExpanded {
                if activeExpenses.isEmpty {
                    HStack {
                        Text("No transactions yet")
                            .font(DType.footnote)
                            .foregroundStyle(DColor.Text.secondary)
                        Spacer()
                    }
                    .padding(.vertical, DSpacing.s)
                    .padding(.leading, 44 + DSpacing.m + DSpacing.l)
                    .padding(.trailing, DSpacing.l)
                    .padding(.bottom, DSpacing.xs)
                } else {
                    VStack(spacing: 0) {
                        ForEach(activeExpenses.sorted { $0.date > $1.date }) { expense in
                            transactionRow(expense)
                        }
                    }
                    .background(DColor.Surface.elevated)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    // MARK: - Transaction row

    @ViewBuilder
    private func transactionRow(_ expense: Expense) -> some View {
        HStack(spacing: DSpacing.m) {
            // Initials circle — placed in a badge-width slot so it lines up under the
            // category icon above, making the row read as nested beneath the category.
            let initials: String = {
                let parts = expense.addedByName.split(separator: " ")
                let letters = parts.prefix(2).compactMap { $0.first }.map(String.init).joined().uppercased()
                return letters.isEmpty ? String(expense.addedByName.prefix(1)).uppercased() : letters
            }()

            Text(initials.isEmpty ? "?" : initials)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(avatarColor(for: expense.addedByName), in: Circle())
                .frame(width: 44)

            VStack(alignment: .leading, spacing: DSpacing.xxs) {
                HStack(spacing: DSpacing.xs) {
                    Text(expense.title)
                        .font(DType.subheadline)
                        .foregroundStyle(DColor.Text.primary)
                        .lineLimit(1)
                    if expense.recurringSourceID != nil {
                        Text("🔁")
                            .font(.system(size: 11))
                    }
                }
                Text(byLine(for: expense))
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
            }

            Spacer()

            Text(service.formatted(expense.amount, currencyCode: budget.currencyCode))
                .font(DType.footnote)
                .fontWeight(.medium)
                .foregroundStyle(DColor.Text.primary)
        }
        .padding(.vertical, DSpacing.s)
        .padding(.leading, DSpacing.l)
        .padding(.trailing, DSpacing.l)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                if let coordinator = expensesCoordinator {
                    // Sets wasManuallyDeleted=true, saves, and pushes the tombstone so the
                    // partner's copy is removed too. The @Query filters out deleted rows,
                    // so the row disappears without a hard local delete.
                    Task { await coordinator.deleteExpense(expense) }
                } else {
                    expense.wasManuallyDeleted = true
                    modelContext.delete(expense)
                    try? modelContext.save()
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }

        Divider()
            .padding(.leading, DSpacing.l + 44 + DSpacing.m)
    }

    private func byLine(for expense: Expense) -> String {
        let name = expense.addedByUserID == currentUserID ? "You" : expense.addedByName
        let dateStr = expense.date.formatted(.dateTime.month(.abbreviated).day())
        return "by \(name) · \(dateStr)"
    }
}
