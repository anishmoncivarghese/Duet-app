// Duet/Duet/Features/Expenses/Views/CategoryEditSheet.swift
import Foundation
import SwiftUI
import SwiftData

struct CategoryEditSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var budgets: [HouseholdBudget]

    /// The SwiftData record being edited (nil when creating new or editing a built-in with no override yet).
    let category: ExpenseCategory?
    /// When non-nil, we are editing a built-in category (may not have a SwiftData record yet).
    let editingBuiltInID: UUID?

    @State private var name = ""
    @State private var emoji = "💰"
    @State private var limitText = ""
    @State private var showEmojiPicker = false

    /// Create from a SwiftData category (custom or existing built-in override).
    init(category: ExpenseCategory?) {
        self.category = category
        self.editingBuiltInID = nil
    }

    /// Create from a CategoryDisplay — used when tapping a built-in row.
    init(display: CategoryDisplay) {
        if display.isBuiltIn {
            self.category = nil
            self.editingBuiltInID = display.id
        } else {
            // If it came from SwiftData it won't be isBuiltIn, but we don't have the SwiftData
            // object here. This path is a fallback; callers should prefer init(category:).
            self.category = nil
            self.editingBuiltInID = nil
        }
    }

    /// When editing a built-in category, the icon is fixed (tinted SF-symbol badge)
    /// rather than an editable emoji. Returns nil for user-created categories.
    private var builtInDisplay: CategoryDisplay? {
        if let cat = category, cat.isBuiltIn { return CategoryDisplay(from: cat) }
        if let id = editingBuiltInID, let b = BuiltInCategory.find(id: id) { return CategoryDisplay(from: b) }
        return nil
    }

    private static let emojiOptions = [
        "🏠","🛒","🍽️","⛽","🎬","🏥","🛍️","💡","✈️","📦",
        "🚗","🚌","🏋️","📚","💊","🎮","🎵","☕","🍕","🐾",
        "🌿","🧴","👔","👟","💍","🎁","🏦","📱","💻","🖥️",
        "🏗️","🔧","🧹","🌊","⛵","🎨","📷","🎯","🏆","❤️",
        "💰","💳","🏧","📊","🔑","🪴","🧸","🎪","🎭","🌮",
        "🥗","🍰","🧃","🛁","🪑","🛋️","🖼️","🪟","🛏️","🏡"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: DSpacing.m) {
                        if let bd = builtInDisplay {
                            CategoryIconBadge(display: bd, size: 44)
                        } else {
                            Button(emoji) { showEmojiPicker.toggle() }
                                .font(.title)
                                .frame(width: 44, height: 44)
                        }
                        TextField("Category name", text: $name)
                    }
                }
                .listRowBackground(DColor.Surface.card)

                Section("Monthly limit (optional)") {
                    HStack {
                        Text(currencySymbol).foregroundStyle(.secondary)
                        TextField("0 = no limit", text: $limitText)
                            .keyboardType(.decimalPad)
                    }
                }
                .listRowBackground(DColor.Surface.card)

                if showEmojiPicker {
                    Section("Choose emoji") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 8) {
                            ForEach(Self.emojiOptions, id: \.self) { e in
                                Button(e) {
                                    emoji = e
                                    showEmojiPicker = false
                                }
                                .font(.title2)
                                .frame(width: 36, height: 36)
                                .background(
                                    emoji == e ? Color.accentColor.opacity(0.2) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6)
                                )
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(DColor.Surface.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle(category == nil && editingBuiltInID == nil ? "New Category" : "Edit Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let cat = category {
                    name = cat.name
                    emoji = cat.emoji
                    limitText = cat.monthlyLimit > 0 ? "\(Int(cat.monthlyLimit))" : ""
                } else if let builtInID = editingBuiltInID,
                          let builtin = BuiltInCategory.find(id: builtInID) {
                    name = builtin.name
                    emoji = builtin.emoji
                    limitText = ""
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
        let code = budgets.first?.currencyCode ?? "INR"
        Self.symbolFormatter.currencyCode = code
        return Self.symbolFormatter.currencySymbol ?? code
    }

    private func save() {
        let limit = Double(limitText) ?? 0
        if let cat = category {
            // Editing an existing SwiftData category record
            cat.name = name.trimmingCharacters(in: .whitespaces)
            cat.emoji = emoji
            cat.monthlyLimit = limit
        } else if let builtInID = editingBuiltInID {
            // Upserting a built-in override — find or create an ExpenseCategory with the built-in's UUID
            let existing = (try? modelContext.fetch(
                FetchDescriptor<ExpenseCategory>(predicate: #Predicate { $0.id == builtInID })
            )) ?? []
            if let existing = existing.first {
                existing.name = name.trimmingCharacters(in: .whitespaces)
                existing.emoji = emoji
                existing.monthlyLimit = limit
            } else {
                let builtin = BuiltInCategory.find(id: builtInID)
                let cat = ExpenseCategory(
                    id: builtInID,
                    name: name.trimmingCharacters(in: .whitespaces),
                    emoji: emoji,
                    monthlyLimit: limit,
                    sortOrder: builtin?.sortOrder ?? 0,
                    isBuiltIn: true
                )
                modelContext.insert(cat)
            }
        } else {
            // Creating a brand-new custom category
            let cat = ExpenseCategory()
            cat.name = name.trimmingCharacters(in: .whitespaces)
            cat.emoji = emoji
            cat.monthlyLimit = limit
            let existing = (try? modelContext.fetch(FetchDescriptor<ExpenseCategory>())) ?? []
            cat.sortOrder = (existing.map(\.sortOrder).max() ?? -1) + 1
            modelContext.insert(cat)
        }
        try? modelContext.save()
        dismiss()
    }
}
