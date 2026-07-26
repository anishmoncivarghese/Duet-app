// Duet/Duet/Features/Expenses/Views/ExpenseMonitorView.swift
import SwiftData
import SwiftUI

struct ExpenseMonitorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState
    @Environment(ExpensesCoordinator.self) private var expensesCoordinator: ExpensesCoordinator?

    @Query private var allExpenses: [Expense]
    @Query(sort: \ExpenseCategory.sortOrder) private var userCategories: [ExpenseCategory]
    @Query private var budgets: [HouseholdBudget]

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

    @State private var displayMonth: Date = Date()
    @State private var expandedCategories: Set<UUID> = []
    @State private var showAddExpense: Bool = false
    @State private var showSettings: Bool = false

    private let service = BudgetService()

    /// Stable sentinel UUID used as the key for the "Uncategorised" accordion entry.
    // swiftlint:disable:next force_unwrapping
    private static let uncategorisedBucketID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    private var currentUserID: String {
        UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
    }

    /// First (and only expected) household budget record.
    private var budget: HouseholdBudget? {
        budgets.first
    }

    /// Expenses falling within the current display month window, excluding deleted.
    private var monthExpenses: [Expense] {
        guard let budget else { return [] }
        let (start, end) = service.monthWindow(for: displayMonth, resetDay: budget.budgetResetDay)
        return allExpenses.filter { $0.date >= start && $0.date < end && !$0.wasManuallyDeleted }
    }

    private var totalSpent: Double {
        service.totalSpent(expenses: monthExpenses)
    }

    private var totalMonthlyLimit: Double {
        budget?.totalMonthlyLimit ?? 0
    }

    private var fill: Double {
        service.budgetFill(spent: totalSpent, limit: totalMonthlyLimit)
    }

    private var currencyCode: String {
        budget?.currencyCode ?? "INR"
    }

    var body: some View {
        if appState.partnership == nil {
            PairingPromptView(
                icon: "creditcard.fill",
                iconColor: .teal,
                title: "Shared Expenses",
                description: "Track household spending together — both of you log expenses, set a shared budget, and see exactly where your money goes as a couple.",
                partnerBenefit: "Both partners log expenses; see shared monthly totals and budgets"
            )
            .navigationTitle("Expenses")
            .navigationBarTitleDisplayMode(.inline)
        } else {
        ScrollView {
                VStack(spacing: DSpacing.l) {
                    monthNavigationHeader
                    budgetRing
                    categoryList
                }
                .padding(.horizontal, DSpacing.l)
                .padding(.bottom, 80) // clearance for FAB
            }
            .background(DColor.Surface.base)
            .navigationTitle("Expenses")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(DColor.Text.primary)
                    }
                }
            }
            .navigationDestination(isPresented: $showSettings) {
                BudgetSettingsView()
            }
            .overlay(alignment: .bottomTrailing) {
                fabButton
            }
            .sheet(isPresented: $showAddExpense) {
                AddExpenseSheet(currentUserID: currentUserID)
            }
            .task {
                // Pull partner changes from the shared zone on open (not just on app launch).
                await expensesCoordinator?.handleIncomingZoneChange()
                // Create the shared budget locally if this device has none yet
                // (only ever created via CloudKit sync otherwise) — without it the
                // month-window guard blanks the whole list. Paired branch only.
                HouseholdBudget.ensure(in: modelContext)
                do {
                    try await ExpenseSweeper.runSweep(context: modelContext)
                } catch {
                    assertionFailure("ExpenseSweeper failed: \(error)")
                }
            }
        }   // end else (paired)
    }

    // MARK: - Month navigation

    private var monthNavigationHeader: some View {
        HStack {
            Button { shiftMonth(by: -1) } label: {
                Image(systemName: "chevron.left")
                    .foregroundStyle(DColor.Brand.primary)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            Spacer()
            Text(displayMonth.formatted(.dateTime.month(.wide).year()))
                .font(DType.subheadline)
                .fontWeight(.medium)
                .frame(minWidth: 120)
                .foregroundStyle(DColor.Text.primary)
            Spacer()
            Button { shiftMonth(by: 1) } label: {
                Image(systemName: "chevron.right")
                    .foregroundStyle(DColor.Brand.primary)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
        }
        .padding(.top, DSpacing.s)
    }

    // MARK: - Budget ring

    private var budgetRing: some View {
        ZStack {
            Circle()
                .stroke(Color(.systemGray5), lineWidth: 14)
            Circle()
                .trim(from: 0, to: totalMonthlyLimit > 0 ? min(fill, 1.0) : 0)
                .stroke(
                    service.statusColor(fill: fill),
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut, value: fill)

            VStack(spacing: DSpacing.xxs) {
                Text(service.formatted(totalSpent, currencyCode: currencyCode))
                    .font(DType.numericBody)
                    .foregroundStyle(DColor.Text.primary)
                if totalMonthlyLimit > 0 {
                    Text("of \(service.formatted(totalMonthlyLimit, currencyCode: currencyCode))")
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                } else {
                    Text("no budget set")
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                }
            }
        }
        .frame(width: 130, height: 130)
        .padding(.vertical, DSpacing.s)
    }

    // MARK: - Category accordion

    private var expensesByCategory: [UUID?: [Expense]] {
        Dictionary(grouping: monthExpenses) { $0.categoryID }
    }

    private var categoryList: some View {
        VStack(spacing: 0) {
            ForEach(allCategories) { cat in
                let catExpenses = expensesByCategory[cat.id] ?? []
                let isExpanded = Binding<Bool>(
                    get: { expandedCategories.contains(cat.id) },
                    set: { expanded in
                        if expanded {
                            expandedCategories.insert(cat.id)
                        } else {
                            expandedCategories.remove(cat.id)
                        }
                    }
                )
                if let budget {
                    ExpenseCategoryRow(
                        category: cat,
                        expenses: catExpenses,
                        budget: budget,
                        currentUserID: currentUserID,
                        isExpanded: isExpanded
                    )
                    Divider()
                }
            }

            // Uncategorised bucket
            let uncatExpenses = monthExpenses.filter { $0.categoryID == nil }
            let uncatID = Self.uncategorisedBucketID
            let uncatExpanded = Binding<Bool>(
                get: { expandedCategories.contains(uncatID) },
                set: { expanded in
                    if expanded {
                        expandedCategories.insert(uncatID)
                    } else {
                        expandedCategories.remove(uncatID)
                    }
                }
            )
            if let budget {
                ExpenseCategoryRow(
                    category: nil,
                    expenses: uncatExpenses,
                    budget: budget,
                    currentUserID: currentUserID,
                    isExpanded: uncatExpanded
                )
            }
        }
        .background(DColor.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: DRadius.md, style: .continuous))
        .dShadow(DShadow.low)
    }

    // MARK: - FAB

    private var fabButton: some View {
        Button {
            showAddExpense = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(DColor.Brand.primary, in: Circle())
                .dShadow(DShadow.medium)
        }
        .padding(.trailing, DSpacing.xl)
        .padding(.bottom, DSpacing.xl)
    }

    // MARK: - Helpers

    private func shiftMonth(by delta: Int) {
        if let shifted = Calendar.current.date(byAdding: .month, value: delta, to: displayMonth) {
            displayMonth = shifted
        }
    }
}
