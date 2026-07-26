// Duet/Duet/Duet/Features/Shopping/Views/ShoppingListDetailView.swift
import SwiftData
import SwiftUI

struct ShoppingListDetailView: View {
    @Environment(ShoppingCoordinator.self) private var coordinator: ShoppingCoordinator?
    @Environment(AppState.self) private var state
    let list: ShoppingList
    let readOnly: Bool

    @Query private var allItems: [ShoppingItem]
    @State private var addingItem = false
    @State private var newItemName = ""
    @State private var newItemQuantity = ""
    @State private var newItemCategory: ShoppingCategory = .other
    @State private var showRenameSheet = false
    @State private var showReopenAlert = false
    @FocusState private var nameFieldFocused: Bool

    init(list: ShoppingList, readOnly: Bool = false) {
        self.list = list
        self.readOnly = readOnly
    }

    private var partnership: Partnership? { state.partnership }
    private var listID: UUID { list.id }

    private var items: [ShoppingItem] { allItems.filter { $0.listID == listID } }
    private var checkedCount: Int { items.filter(\.isChecked).count }

    /// Items grouped by category (store-aisle order); within a group, unchecked first.
    private var grouped: [(ShoppingCategory, [ShoppingItem])] {
        let byCat = Dictionary(grouping: items, by: \.category)
        return byCat.keys.sorted { $0.sortOrder < $1.sortOrder }.map { cat in
            let sorted = (byCat[cat] ?? []).sorted { a, b in
                a.isChecked != b.isChecked ? !a.isChecked : a.sortOrder < b.sortOrder
            }
            return (cat, sorted)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSpacing.l) {
                if !items.isEmpty {
                    progressBar
                    if !readOnly && checkedCount == items.count {
                        archiveCompletedBar
                    }
                    ForEach(grouped, id: \.0) { category, catItems in
                        categorySection(category: category, items: catItems)
                    }
                } else {
                    Text("No items yet — add one below.")
                        .font(DType.subheadline)
                        .foregroundStyle(DColor.Text.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                }
                if readOnly {
                    Button("Re-open") { showReopenAlert = true }
                        .font(DType.subheadline).fontWeight(.semibold)
                        .foregroundStyle(DColor.Brand.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, DSpacing.s)
                }
            }
            .padding(.horizontal, DSpacing.l)
            .padding(.vertical, DSpacing.m)
        }
        .background(DColor.Surface.base)
        .safeAreaInset(edge: .bottom) {
            if !readOnly { addItemBar }
        }
        .navigationTitle(list.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !readOnly {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Rename") { showRenameSheet = true }
                }
            }
        }
        .sheet(isPresented: $showRenameSheet) {
            RenameListSheet(list: list).environment(coordinator)
        }
        .alert("Re-open list?", isPresented: $showReopenAlert) {
            Button("Re-open", role: .destructive) {
                Task { try? await coordinator?.reopenList(list) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will uncheck all items.")
        }
    }

    // MARK: - Progress

    private var progressBar: some View {
        let total = items.count
        let done = checkedCount
        return HStack(spacing: DSpacing.m) {
            Image(systemName: "basket.fill").foregroundStyle(DColor.Text.secondary)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(DColor.Surface.elevated).frame(height: 8)
                    Capsule()
                        .fill(LinearGradient(colors: [.pink, .orange], startPoint: .leading, endPoint: .trailing))
                        .frame(width: total > 0 ? geo.size.width * CGFloat(done) / CGFloat(total) : 0, height: 8)
                }
            }
            .frame(height: 8)
            Text("\(done) of \(total)").font(DType.caption.weight(.semibold)).foregroundStyle(DColor.Text.secondary)
        }
    }

    // MARK: - Archive completed list

    /// Shown when every item is ticked: the list stays in Active until the user
    /// explicitly archives it here (no auto-archive — it yanked the list mid-shop).
    private var archiveCompletedBar: some View {
        Button {
            Task { try? await coordinator?.archiveList(list) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                Text("All done — Archive list")
                    .fontWeight(.semibold)
            }
            .font(DType.subheadline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, DSpacing.m)
            .background(LinearGradient(colors: [.pink, .orange], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Category card

    private func categorySection(category: ShoppingCategory, items: [ShoppingItem]) -> some View {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: category.iconName).font(.caption)
                    Text(category.displayName.uppercased()).font(.caption2).fontWeight(.bold)
                }
                .foregroundStyle(category.tint)
                Spacer()
                Text("\(items.count)")
                    .font(.caption2).fontWeight(.bold).foregroundStyle(category.tint)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(category.tint.opacity(0.18), in: Capsule())
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    itemRow(item)
                    if index < items.count - 1 {
                        Divider().padding(.leading, 52)
                    }
                }
            }
            .background(DColor.Surface.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(DColor.Border.subtle, lineWidth: 1)
            )
            .dShadow(DShadow.medium)
        }
    }

    @ViewBuilder
    private func itemRow(_ item: ShoppingItem) -> some View {
        let cat = item.category
        HStack(spacing: 12) {
            Button { Task { await toggle(item) } } label: {
                if item.isChecked {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.system(size: 26))
                } else {
                    Circle().stroke(DColor.Text.secondary.opacity(0.6), lineWidth: 1.5).frame(width: 24, height: 24)
                }
            }
            .buttonStyle(.plain)

            Text(item.name)
                .font(DType.body).fontWeight(.semibold)
                .strikethrough(item.isChecked, color: DColor.Text.secondary)
                .foregroundStyle(item.isChecked ? DColor.Text.secondary : DColor.Text.primary)
                .lineLimit(1)
            Spacer()
            if !item.quantity.isEmpty {
                Text(item.quantity)
                    .font(DType.caption.weight(.semibold)).foregroundStyle(cat.tint)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(cat.tint.opacity(0.18), in: Capsule())
            }
            initialsView(
                userID: item.checkedByUserID ?? item.addedByUserID,
                name: item.checkedByName ?? item.addedByName
            )
        }
        .padding(.horizontal, 14).padding(.vertical, 14)
        .opacity(item.isChecked ? 0.7 : 1.0)
        .contentShape(Rectangle())
        .contextMenu {
            Button(role: .destructive) {
                Task { try? await coordinator?.deleteItem(item) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func initialsView(userID: String, name: String) -> some View {
        ZStack {
            Circle().fill(attributionColor(for: userID))
            Text(Self.initials(from: name))
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: 30, height: 30)
    }

    // MARK: - Add item

    private var addItemBar: some View {
        VStack(spacing: 0) {
            Divider()
            if addingItem {
                VStack(spacing: DSpacing.s) {
                    HStack(spacing: 12) {
                        Circle().stroke(Color(.systemGray3), lineWidth: 2).frame(width: 24, height: 24)
                        VStack(alignment: .leading, spacing: 3) {
                            TextField("Item name", text: $newItemName)
                                .focused($nameFieldFocused)
                                .font(DType.subheadline)
                                .onSubmit { Task { await submitItem() } }
                            TextField("Qty (optional)", text: $newItemQuantity)
                                .font(DType.caption)
                                .foregroundStyle(DColor.Text.secondary)
                        }
                        Spacer()
                    }
                    // Category picker
                    HStack {
                        Menu {
                            ForEach(ShoppingCategory.allCases) { c in
                                Button { newItemCategory = c } label: { Label(c.displayName, systemImage: c.iconName) }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: newItemCategory.iconName)
                                Text(newItemCategory.displayName)
                                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                            }
                            .font(DType.caption.weight(.semibold))
                            .foregroundStyle(newItemCategory.tint)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(newItemCategory.tint.opacity(0.15), in: Capsule())
                        }
                        Spacer()
                    }
                    HStack(spacing: DSpacing.m) {
                        Button("Cancel") {
                            addingItem = false
                            newItemName = ""; newItemQuantity = ""
                        }
                        .font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
                        Spacer()
                        Button { Task { await submitItem() } } label: {
                            Label("Add Item", systemImage: "plus")
                                .font(DType.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, DSpacing.l).padding(.vertical, DSpacing.s)
                                .background(
                                    newItemName.trimmingCharacters(in: .whitespaces).isEmpty
                                        ? DColor.Brand.primary.opacity(0.4) : DColor.Brand.primary,
                                    in: RoundedRectangle(cornerRadius: 10)
                                )
                        }
                        .disabled(newItemName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .padding(.horizontal, DSpacing.l).padding(.vertical, DSpacing.m)
                .background(DColor.Surface.base)
            } else {
                Button {
                    addingItem = true
                    nameFieldFocused = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 22)).foregroundStyle(DColor.Brand.primary)
                        Text("Add item…").font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
                        Spacer()
                    }
                    .padding(.horizontal, DSpacing.l).padding(.vertical, DSpacing.l)
                    .background(DColor.Surface.base)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Actions

    private func toggle(_ item: ShoppingItem) async {
        if item.isChecked {
            try? await coordinator?.uncheckItem(item)
        } else {
            await checkItem(item)
        }
    }

    private func checkItem(_ item: ShoppingItem) async {
        guard let p = partnership else { return }
        let myID = UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
        let myName = p.iAmPartnerA ? (p.partnerADisplayName ?? "") : (p.partnerBDisplayName ?? "")
        try? await coordinator?.checkItem(item, by: myID, byName: myName)
    }

    private func submitItem() async {
        let trimmed = newItemName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let p = partnership else { return }
        let myID = UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
        let myName = p.iAmPartnerA ? (p.partnerADisplayName ?? "") : (p.partnerBDisplayName ?? "")
        try? await coordinator?.addItem(
            to: list, name: trimmed,
            quantity: newItemQuantity.trimmingCharacters(in: .whitespaces),
            category: newItemCategory,
            byUserID: myID, byName: myName
        )
        newItemName = ""; newItemQuantity = ""
        // Keep the form (and chosen category) open so the user can add more items.
    }

    private func attributionColor(for userID: String) -> Color {
        guard let p = partnership else { return Color(.systemGray) }
        return userID == (p.partnerAId ?? "")
            ? Color(red: 0.369, green: 0.612, blue: 0.961)   // inviter blue
            : Color(red: 1.0, green: 0.420, blue: 0.420)     // acceptor coral
    }

    private static func initials(from name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "?" }
        let chars = Array(trimmed.uppercased())
        if chars.count == 1 { return "?" }
        return String(chars.prefix(2))
    }
}
