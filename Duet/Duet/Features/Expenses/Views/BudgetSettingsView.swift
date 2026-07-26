// Duet/Duet/Features/Expenses/Views/BudgetSettingsView.swift
import Foundation
import SwiftUI
import SwiftData

struct BudgetSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ExpensesCoordinator.self) private var expensesCoordinator: ExpensesCoordinator?
    @Query(sort: \ExpenseCategory.sortOrder) private var userCategories: [ExpenseCategory]
    @Query private var budgets: [HouseholdBudget]

    @State private var editingCategory: ExpenseCategory? = nil
    @State private var editingBuiltIn: CategoryDisplay? = nil
    @State private var showAddCategory = false
    @State private var showDeleteAlert = false
    @State private var categoryToDelete: ExpenseCategory? = nil
    @FocusState private var limitFocused: Bool

    private var budget: HouseholdBudget? { budgets.first }
    private let service = BudgetService()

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

    /// Returns the SwiftData record for a given ID if one exists.
    private func swiftDataCategory(for id: UUID) -> ExpenseCategory? {
        userCategories.first { $0.id == id }
    }

    private var limitBinding: Binding<String> {
        Binding(
            get: {
                guard let limit = budget?.totalMonthlyLimit, limit > 0 else { return "" }
                return limit.truncatingRemainder(dividingBy: 1) == 0
                    ? String(Int(limit))
                    : String(limit)
            },
            set: { text in
                // Ensure a budget exists before writing — otherwise the optional
                // chain was a silent no-op and the field snapped back to 0.
                let b = budget ?? HouseholdBudget.ensure(in: modelContext)
                b.totalMonthlyLimit = Double(text) ?? 0
                try? modelContext.save()
                Task { await expensesCoordinator?.saveBudget(b) }
            }
        )
    }

    var body: some View {
        Form {
            Section("General") {
                HStack {
                    Text("Currency")
                    Spacer()
                    Picker("", selection: Binding(
                        get: { budget?.currencyCode ?? "INR" },
                        set: { budget?.currencyCode = $0; try? modelContext.save() }
                    )) {
                        ForEach(["INR","USD","EUR","GBP","AED","SGD","AUD","CAD"], id: \.self) { code in
                            Text("\(currencyFlag(code)) \(code)").tag(code)
                        }
                    }
                    .pickerStyle(.menu)
                }

                HStack {
                    Text("Budget resets")
                    Spacer()
                    Stepper(
                        "\(budget?.budgetResetDay ?? 1) of month",
                        value: Binding(
                            get: { budget?.budgetResetDay ?? 1 },
                            set: { budget?.budgetResetDay = max(1, min(28, $0)); try? modelContext.save() }
                        ),
                        in: 1...28
                    )
                }
            }
            .listRowBackground(DColor.Surface.card)

            Section("Monthly Budget") {
                HStack {
                    Text("Monthly Total Budget")
                    Spacer()
                    TextField("0", text: limitBinding)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 100)
                        .focused($limitFocused)
                }

                if let unalloc = service.unallocated(budget: budget ?? HouseholdBudget(), categories: Array(userCategories)) {
                    HStack {
                        Text("Unallocated").foregroundStyle(.secondary)
                        Spacer()
                        Text(service.formatted(unalloc, currencyCode: budget?.currencyCode ?? "INR"))
                            .foregroundStyle(unalloc >= 0 ? .green : .red)
                    }
                }
            }
            .listRowBackground(DColor.Surface.card)

            Section("Category Limits") {
                ForEach(allCategories) { cat in
                    Button {
                        if let record = swiftDataCategory(for: cat.id) {
                            editingCategory = record
                        } else {
                            editingBuiltIn = cat
                        }
                    } label: {
                        HStack(spacing: DSpacing.m) {
                            CategoryIconBadge(display: cat, size: 40)
                            Text(cat.name)
                                .foregroundStyle(DColor.Text.primary)
                            Spacer()
                            Text(cat.monthlyLimit > 0
                                 ? service.formatted(cat.monthlyLimit, currencyCode: budget?.currencyCode ?? "INR")
                                 : "No limit")
                                .foregroundStyle(.secondary).font(.subheadline)
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        if let record = swiftDataCategory(for: cat.id), !record.isBuiltIn {
                            Button(role: .destructive) {
                                categoryToDelete = record
                                showDeleteAlert = true
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .onMove(perform: reorderCategories)

                Button("Add category") { showAddCategory = true }
                    .foregroundStyle(Color.accentColor)
            }
            .listRowBackground(DColor.Surface.card)

            Section {
                NavigationLink("Recurring Expenses", destination: RecurringExpensesView())
            }
            .listRowBackground(DColor.Surface.card)
        }
        .scrollContentBackground(.hidden)
        .background(DColor.Surface.base)
        .navigationTitle("Budget Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { HouseholdBudget.ensure(in: modelContext) }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { EditButton() } }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { limitFocused = false }
            }
        }
        .sheet(item: $editingCategory) { cat in
            CategoryEditSheet(category: cat)
        }
        .sheet(item: $editingBuiltIn) { display in
            CategoryEditSheet(display: display)
        }
        .sheet(isPresented: $showAddCategory) {
            CategoryEditSheet(category: nil)
        }
        .alert("Delete category?", isPresented: $showDeleteAlert, presenting: categoryToDelete) { cat in
            Button("Delete", role: .destructive) {
                CategoryDeletionService.delete(cat, context: modelContext)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This will clear the category from all expenses and permanently delete any recurring templates using it.")
        }
    }

    private func reorderCategories(from source: IndexSet, to destination: Int) {
        var sorted = allCategories
        sorted.move(fromOffsets: source, toOffset: destination)
        for (index, display) in sorted.enumerated() {
            if let record = swiftDataCategory(for: display.id) {
                record.sortOrder = index
            }
        }
        try? modelContext.save()
    }

    private func currencyFlag(_ code: String) -> String {
        let flags = ["INR":"🇮🇳","USD":"🇺🇸","EUR":"🇪🇺","GBP":"🇬🇧",
                     "AED":"🇦🇪","SGD":"🇸🇬","AUD":"🇦🇺","CAD":"🇨🇦"]
        return flags[code] ?? "🏳️"
    }
}
