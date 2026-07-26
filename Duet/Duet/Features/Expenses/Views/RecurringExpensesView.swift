// Duet/Duet/Features/Expenses/Views/RecurringExpensesView.swift
import Foundation
import SwiftUI
import SwiftData

struct RecurringExpensesView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ExpensesCoordinator.self) private var expensesCoordinator: ExpensesCoordinator?
    @Query(
        filter: #Predicate<RecurringExpense> { $0.isActive },
        sort: \RecurringExpense.createdAt,
        order: .reverse
    ) private var templates: [RecurringExpense]
    @Query(sort: \ExpenseCategory.sortOrder) private var userCategories: [ExpenseCategory]
    @Query private var budgets: [HouseholdBudget]

    private let service = BudgetService()
    private var currencyCode: String { budgets.first?.currencyCode ?? "INR" }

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

    private func resolvedCategory(_ id: UUID?) -> CategoryDisplay? {
        guard let id else { return nil }
        return allCategories.first { $0.id == id }
    }

    @State private var editingTemplate: RecurringExpense? = nil

    var body: some View {
        List {
            if templates.isEmpty {
                ContentUnavailableView(
                    "No recurring expenses",
                    systemImage: "arrow.clockwise",
                    description: Text("Enable 'Recurring' when adding an expense.")
                )
            } else {
                ForEach(templates) { template in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("\(resolvedCategory(template.categoryID)?.emoji ?? "📦") \(template.title)")
                                .font(.subheadline).fontWeight(.semibold)
                            Spacer()
                            Text(service.formatted(template.amount, currencyCode: currencyCode))
                                .font(.subheadline)
                        }
                        Text(subtitleText(for: template))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { editingTemplate = template }
                    .swipeActions(edge: .trailing) {
                        Button {
                            template.isActive = false
                            try? modelContext.save()
                            // Push the deactivated template so the partner stops generating it too.
                            let captured = template
                            Task { await expensesCoordinator?.saveRecurring(captured) }
                        } label: {
                            Label("Deactivate", systemImage: "pause.circle")
                        }
                        .tint(.orange)
                    }
                }
            }
        }
        .navigationTitle("Recurring Expenses")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingTemplate) { template in
            RecurringExpenseEditSheet(template: template)
        }
    }

    private func subtitleText(for template: RecurringExpense) -> String {
        let ordinal = ordinalSuffix(template.dayOfMonth)
        var text = "Every \(template.dayOfMonth)\(ordinal) of month"
        if let end = template.endDate {
            text += " · ends \(end.formatted(.dateTime.month(.abbreviated).year()))"
        }
        return text
    }

    private func ordinalSuffix(_ n: Int) -> String {
        switch n { case 1: "st"; case 2: "nd"; case 3: "rd"; default: "th" }
    }
}
