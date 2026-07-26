// Duet/Duet/Features/Expenses/Views/AddExpenseSheet.swift
import Foundation
import SwiftData
import SwiftUI

struct AddExpenseSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(ExpensesCoordinator.self) private var expensesCoordinator: ExpensesCoordinator?
    @Query(sort: \ExpenseCategory.sortOrder) private var userCategories: [ExpenseCategory]
    @Query private var budgets: [HouseholdBudget]

    let currentUserID: String

    @State private var title = ""
    @State private var amountText = ""
    @State private var selectedCategoryID: UUID?
    @State private var date = Date()
    @State private var note = ""
    @State private var isRecurring = false
    @State private var recurringDay = 1
    @State private var recurringEndDate: Date?
    @State private var showEndDatePicker = false

    private var amount: Double { Double(amountText.replacingOccurrences(of: ",", with: "")) ?? 0 }
    private var canSave: Bool { amount > 0 && !title.trimmingCharacters(in: .whitespaces).isEmpty }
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    amountSection
                    titleField
                    categoryPicker
                    dateRow
                    recurringSection
                }
                .padding()
            }
            .background(DColor.Surface.base)
            .navigationTitle("Add Expense")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { saveAndDismiss() }
                        .fontWeight(.semibold)
                        .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.large])
    }

    private var amountSection: some View {
        VStack(spacing: 4) {
            Text("AMOUNT").font(.caption2).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Text(currencySymbol).font(.title2).foregroundStyle(.secondary)
                TextField("0", text: $amountText)
                    .font(.system(size: 40, weight: .light))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.center)
                    .overlay(alignment: .bottom) {
                        Rectangle().frame(height: 2).foregroundStyle(Color.accentColor)
                    }
                    .frame(minWidth: 80)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("WHAT FOR").font(.caption2).foregroundStyle(.secondary)
            TextField("e.g. Big Basket", text: $title)
                .padding(12)
                .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(DColor.Border.subtle, lineWidth: 1))
        }
    }

    private var categoryPicker: some View {
        // Wrapping flow grid — all categories visible at once (no hidden horizontal scroll).
        CategoryFlowLayout(spacing: 8, rowSpacing: 8) {
            ForEach(allCategories) { cat in
                let selected = selectedCategoryID == cat.id
                let tint = CategoryVisual.forCategory(id: cat.id)?.tint ?? DColor.Brand.primary
                Button {
                    selectedCategoryID = selected ? nil : cat.id
                } label: {
                    HStack(spacing: 6) {
                        if let visual = CategoryVisual.forCategory(id: cat.id) {
                            Image(systemName: visual.symbol)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(tint)
                        } else {
                            Text(cat.emoji).font(.system(size: 14))
                        }
                        Text(cat.name)
                            .font(.subheadline.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? tint : DColor.Text.primary)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(
                        selected ? tint.opacity(0.14) : DColor.Surface.card,
                        in: Capsule()
                    )
                    .overlay(Capsule().stroke(selected ? tint : DColor.Border.subtle, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var dateRow: some View {
        HStack {
            Label("Date", systemImage: "calendar")
            Spacer()
            DatePicker("", selection: $date, displayedComponents: .date)
                .labelsHidden()
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
    }

    private var recurringSection: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recurring every month").font(.subheadline)
                    Text("Auto-log on this date each month").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: $isRecurring).labelsHidden()
            }
            .padding(12)

            if isRecurring {
                Divider()
                HStack {
                    Text("Day of month").font(.subheadline)
                    Spacer()
                    Stepper("\(recurringDay)", value: $recurringDay, in: 1...31)
                        .fixedSize()
                }
                .padding(12)

                Divider()
                HStack {
                    Text("End month (optional)").font(.subheadline)
                        .foregroundStyle(showEndDatePicker ? .primary : .secondary)
                    Spacer()
                    Button(showEndDatePicker
                           ? (recurringEndDate.map { $0.formatted(.dateTime.month(.abbreviated).year()) } ?? "None")
                           : "Set") {
                        showEndDatePicker.toggle()
                    }
                    .font(.subheadline)
                }
                .padding(12)

                if showEndDatePicker {
                    DatePicker("", selection: Binding(
                        get: { recurringEndDate ?? Date() },
                        set: { recurringEndDate = $0 }
                    ), displayedComponents: [.date])
                    .datePickerStyle(.graphical)
                    .padding(.horizontal, 12)
                }
            }
        }
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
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

    private func saveAndDismiss() {
        let name = UserDefaults.standard.string(forKey: "com.anishvarghese.Duet.displayName") ?? "Me"
        let saver = ExpenseSaveAction(
            context: modelContext,
            currentUserID: currentUserID,
            currentUserName: name,
            coordinator: expensesCoordinator
        )
        saver.save(
            title: title.trimmingCharacters(in: .whitespaces),
            amount: amount,
            date: date,
            categoryID: selectedCategoryID,
            note: note,
            isRecurring: isRecurring,
            recurringDay: recurringDay,
            recurringEndDate: recurringEndDate
        )
        dismiss()
    }
}
