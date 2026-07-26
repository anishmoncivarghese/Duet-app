// Duet/Duet/Duet/Features/Rewards/Views/EditMenuView.swift
import SwiftData
import SwiftUI

struct EditMenuView: View {
    let coordinator: RewardsCoordinator
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<RewardItem> { $0.isActive }, sort: \RewardItem.sortOrder)
    private var allActiveItems: [RewardItem]
    /// Ghost rows (mirror-imported: blank title) are kept in the store but never rendered
    /// (spec 2026-07-03 Fix B) — without this they show as nameless "0 pts" rows here,
    /// the one Rewards surface the blank-title filter in `menu()` doesn't cover. Same-id
    /// duplicate rows (mirror-reset artifacts) render once — display-deduped, never
    /// deleted (issues.md 2026-07-05).
    private var items: [RewardItem] {
        var seen = Set<UUID>()
        return allActiveItems
            .filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .filter { seen.insert($0.id).inserted }
    }
    @State private var newTitle = ""
    @State private var newCost = 20
    @State private var newIcon = "gift.fill"
    @State private var editingItem: RewardItem?

    private var canAdd: Bool { !newTitle.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DSpacing.l) {
                    addSection
                    currentMenuSection
                }
                .padding(DSpacing.l)
            }
            .background(DColor.Surface.base)
            .navigationTitle("Edit menu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $editingItem) { item in
                RewardItemEditSheet(coordinator: coordinator, item: item)
            }
        }
    }

    // MARK: - Add a reward

    private var addSection: some View {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            sectionHeader("Add a reward")
            VStack(spacing: 0) {
                TextField("Reward title…", text: $newTitle)
                    .padding(DSpacing.m)
                Divider().padding(.leading, DSpacing.m)
                HStack {
                    Text("Cost ").font(DType.body).foregroundStyle(DColor.Text.primary)
                    + Text("\(newCost) pts").font(DType.body.weight(.bold)).foregroundStyle(DColor.Brand.primary)
                    Spacer()
                    stepper
                }
                .padding(DSpacing.m)
                Divider().padding(.leading, DSpacing.m)
                RewardIconPicker(selection: $newIcon)
                    .padding(DSpacing.m)
            }
            .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.lg))
            .overlay(RoundedRectangle(cornerRadius: DRadius.lg).stroke(DColor.Border.subtle, lineWidth: 1))

            Button {
                let t = newTitle.trimmingCharacters(in: .whitespaces)
                guard !t.isEmpty else { return }
                let icon = newIcon
                Task { try? await coordinator.addItem(title: t, cost: newCost, iconName: icon) }
                newTitle = ""; newCost = 20; newIcon = "gift.fill"
            } label: {
                Label("Add reward", systemImage: "plus")
                    .font(DType.headline)
                    .foregroundStyle(canAdd ? DColor.Brand.primary : DColor.Text.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DSpacing.m)
                    .background(DColor.Brand.primary.opacity(canAdd ? 0.10 : 0.0),
                                in: RoundedRectangle(cornerRadius: DRadius.lg))
                    .overlay(RoundedRectangle(cornerRadius: DRadius.lg)
                        .strokeBorder(DColor.Brand.primary.opacity(canAdd ? 0.6 : 0.3),
                                      style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
            }
            .disabled(!canAdd)
        }
    }

    private var stepper: some View {
        HStack(spacing: 0) {
            Button { newCost = max(5, newCost - 5) } label: {
                Image(systemName: "minus").frame(width: 44, height: 34)
                    .foregroundStyle(DColor.Text.secondary)
            }
            Divider().frame(height: 22)
            Button { newCost = min(200, newCost + 5) } label: {
                Image(systemName: "plus").frame(width: 44, height: 34)
                    .foregroundStyle(DColor.Brand.primary)
            }
        }
        .background(DColor.Surface.elevated, in: Capsule())
    }

    // MARK: - Current menu

    private var currentMenuSection: some View {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            sectionHeader("Current menu")
            if items.isEmpty {
                Text("No rewards yet — add one above.")
                    .font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
                    .padding(DSpacing.m)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        editRow(item)
                        if idx < items.count - 1 {
                            Divider().padding(.leading, 44 + 36 + DSpacing.m)
                        }
                    }
                }
                .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.lg))
                .overlay(RoundedRectangle(cornerRadius: DRadius.lg).stroke(DColor.Border.subtle, lineWidth: 1))
            }
        }
    }

    private func editRow(_ item: RewardItem) -> some View {
        let tint = RewardVisual.tint(for: item.iconName)
        return HStack(spacing: DSpacing.s) {
            Button {
                Task { try? await coordinator.removeItem(item) }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            Button { editingItem = item } label: {
                HStack(spacing: DSpacing.s) {
                    RewardIconBadge(iconName: item.iconName, size: 36)
                    Text(item.title)
                        .font(DType.headline).foregroundStyle(DColor.Text.primary)
                        .lineLimit(1)
                    Spacer(minLength: DSpacing.s)
                    Text("\(item.cost) pts")
                        .font(DType.subheadline.weight(.semibold)).foregroundStyle(tint)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, DSpacing.m)
        .padding(.vertical, DSpacing.s)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(DType.caption.weight(.semibold))
            .foregroundStyle(DColor.Text.secondary)
            .kerning(0.5)
    }
}

struct RewardItemEditSheet: View {
    let coordinator: RewardsCoordinator
    let item: RewardItem
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var cost: Int
    @State private var iconName: String

    init(coordinator: RewardsCoordinator, item: RewardItem) {
        self.coordinator = coordinator
        self.item = item
        _title = State(initialValue: item.title)
        _cost = State(initialValue: item.cost)
        _iconName = State(initialValue: item.iconName)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Reward") {
                    TextField("Title", text: $title)
                    Stepper("Cost: \(cost) pts", value: $cost, in: 5...200, step: 5)
                }
                .listRowBackground(DColor.Surface.card)
                Section("Icon") {
                    RewardIconPicker(selection: $iconName)
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                }
                .listRowBackground(DColor.Surface.card)
                Section {
                    Button(role: .destructive) {
                        Task { try? await coordinator.removeItem(item); dismiss() }
                    } label: { Label("Remove from menu", systemImage: "trash") }
                }
                .listRowBackground(DColor.Surface.card)
            }
            .scrollContentBackground(.hidden)
            .background(DColor.Surface.base)
            .navigationTitle("Edit reward")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let t = title.trimmingCharacters(in: .whitespaces)
                        guard !t.isEmpty else { return }
                        let icon = iconName
                        Task { try? await coordinator.updateItem(item, title: t, cost: cost, iconName: icon); dismiss() }
                    }.disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
