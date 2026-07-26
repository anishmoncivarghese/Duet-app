// Duet/Duet/Features/Expenses/Views/RecurringExpenseEditSheet.swift
import Foundation
import SwiftUI
import SwiftData

struct RecurringExpenseEditSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(ExpensesCoordinator.self) private var expensesCoordinator: ExpensesCoordinator?
    @Query(sort: \ExpenseCategory.sortOrder) private var userCategories: [ExpenseCategory]
    @Query private var budgets: [HouseholdBudget]

    let template: RecurringExpense

    @State private var title = ""
    @State private var amountText = ""
    @State private var dayOfMonth = 1
    @State private var selectedCategoryID: UUID?
    @State private var hasEndDate = false
    @State private var endDate = Date()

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

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && (Double(amountText) ?? 0) > 0
    }

    private var currencyCode: String { budgets.first?.currencyCode ?? "INR" }

    var body: some View {
        NavigationStack {
            Form {
                Section("Amount") {
                    HStack {
                        Text(currencySymbol).foregroundStyle(.secondary)
                        TextField("0", text: $amountText)
                            .keyboardType(.decimalPad)
                    }
                }

                Section("Details") {
                    TextField("Title", text: $title)

                    HStack {
                        Text("Day of month")
                        Spacer()
                        Stepper("\(dayOfMonth)", value: $dayOfMonth, in: 1...31)
                            .fixedSize()
                    }
                }

                Section("Category") {
                    CategoryFlowLayout(spacing: 8, rowSpacing: 8) {
                        let noneSelected = selectedCategoryID == nil
                        Button {
                            selectedCategoryID = nil
                        } label: {
                            HStack(spacing: 4) {
                                Text("None")
                                if noneSelected { Image(systemName: "checkmark").font(.caption) }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(
                                noneSelected ? Color.accentColor.opacity(0.15) : Color(.secondarySystemGroupedBackground),
                                in: Capsule()
                            )
                            .overlay(Capsule().stroke(noneSelected ? Color.accentColor : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)

                        ForEach(allCategories) { cat in
                            let selected = selectedCategoryID == cat.id
                            Button {
                                selectedCategoryID = selected ? nil : cat.id
                            } label: {
                                HStack(spacing: 4) {
                                    Text(cat.emoji)
                                    Text(cat.name).font(.subheadline)
                                    if selected { Image(systemName: "checkmark").font(.caption) }
                                }
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(
                                    selected ? Color.accentColor.opacity(0.15) : Color(.secondarySystemGroupedBackground),
                                    in: Capsule()
                                )
                                .overlay(Capsule().stroke(selected ? Color.accentColor : .clear, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("End date") {
                    Toggle("Set end date", isOn: $hasEndDate)
                    if hasEndDate {
                        DatePicker("Ends", selection: $endDate, displayedComponents: .date)
                    }
                }
            }
            .navigationTitle("Edit Recurring")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
            .onAppear {
                title = template.title
                amountText = template.amount > 0 ? String(template.amount) : ""
                dayOfMonth = template.dayOfMonth
                selectedCategoryID = template.categoryID
                if let end = template.endDate {
                    hasEndDate = true
                    endDate = end
                }
            }
        }
    }

    private static let symbolFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .currency
        return f
    }()

    private var currencySymbol: String {
        Self.symbolFormatter.currencyCode = currencyCode
        return Self.symbolFormatter.currencySymbol ?? currencyCode
    }

    private func save() {
        template.title = title.trimmingCharacters(in: .whitespaces)
        template.amount = Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0
        template.dayOfMonth = dayOfMonth
        template.categoryID = selectedCategoryID
        template.endDate = hasEndDate ? endDate : nil
        try? modelContext.save()
        let captured = template
        Task { await expensesCoordinator?.saveRecurring(captured) }
        dismiss()
    }
}
