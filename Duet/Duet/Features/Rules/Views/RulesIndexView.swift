import SwiftData
import SwiftUI

struct RulesIndexView: View {
    @Environment(RulesCoordinator.self) private var coordinator: RulesCoordinator?
    @Environment(AppState.self) private var appState
    @Query(filter: #Predicate<Rule> { $0.deletedAt == nil },
           sort: \Rule.createdAt, order: .reverse)
    private var activeRules: [Rule]

    @State private var showingCreateSheet = false
    @State private var showingRecentlyDeleted = false
    @State private var showEmptyTags = false
    @State private var selectedRule: Rule?

    // Multi-select
    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var showDeleteAllConfirm = false
    @State private var showDeleteSelectedConfirm = false

    private var displayableRules: [Rule] {
        activeRules.filter { rule in
            (rule.versions ?? []).contains {
                $0.stateRaw == RuleVersionState.active.rawValue
            }
        }
    }

    private var groupedByTag: [(RuleTag, [Rule])] {
        RuleTag.allCases.compactMap { tag in
            let rules = displayableRules.filter { $0.tagRaw == tag.rawValue }
            if rules.isEmpty && !showEmptyTags { return nil }
            return (tag, rules)
        }
    }

    var body: some View {
        if coordinator == nil && !appState.shouldShowPairedUI {
            PairingPromptView(
                icon: "doc.text.fill",
                iconColor: .purple,
                title: "Shared Rules",
                description: "Create shared agreements as a couple — from chores to communication. Both of you must agree for a rule to take effect.",
                partnerBenefit: "Rules require both partners to approve before they're active"
            )
            .navigationTitle("Rules")
            .navigationBarTitleDisplayMode(.inline)
        } else if coordinator == nil {
            // Paired, but the coordinator is still building (CloudKit/keys syncing).
            PairedSyncingView()
                .navigationTitle("Rules")
                .navigationBarTitleDisplayMode(.inline)
        } else {
            rulesBody
        }
    }

    @ViewBuilder
    private var rulesBody: some View {
        ScrollView {
            if displayableRules.isEmpty {
                ContentUnavailableView(
                    "No rules yet",
                    systemImage: "doc.text",
                    description: Text("Write your shared agreements as a couple.")
                )
                .frame(maxWidth: .infinity)
                .padding(.top, 80)
            } else {
                LazyVStack(spacing: 22) {
                    ForEach(groupedByTag, id: \.0) { tag, rules in
                        categorySection(tag: tag, rules: rules)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
            }
        }
        .background(DColor.Surface.base)
        .navigationDestination(item: $selectedRule) { rule in
            RuleDetailView(rule: rule)
        }
        .navigationTitle("Rules")
        .task {
            guard let coordinator else { return }
            await coordinator.handleIncomingZoneChange()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                await coordinator.handleIncomingZoneChange()
            }
        }
        .toolbar { toolbarContent }
        .sheet(isPresented: $showingCreateSheet) {
            CreateRuleSheet()
        }
        .navigationDestination(isPresented: $showingRecentlyDeleted) {
            RecentlyDeletedView()
        }
        .confirmationDialog(
            "Delete all \(displayableRules.count) rules?",
            isPresented: $showDeleteAllConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete all", role: .destructive) { deleteAll() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This will delete all shared rules. They can be recovered from Recently Deleted.")
        }
        .confirmationDialog(
            "Delete \(selectedIDs.count) selected rule\(selectedIDs.count == 1 ? "" : "s")?",
            isPresented: $showDeleteSelectedConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) { deleteSelected() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Selected rules can be recovered from Recently Deleted.")
        }
    }

    // MARK: - Category card

    @ViewBuilder
    private func categorySection(tag: RuleTag, rules: [Rule]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                RuleCategoryPill(tag: tag)
                Spacer()
                Text("\(rules.count)")
                    .font(.subheadline)
                    .foregroundStyle(DColor.Text.secondary)
                    .padding(.trailing, 4)
            }
            VStack(spacing: 0) {
                ForEach(Array(rules.enumerated()), id: \.element.id) { index, rule in
                    ruleCardRow(rule, tag: tag)
                    if index < rules.count - 1 {
                        Divider().padding(.leading, 44)
                    }
                }
            }
            .background(DColor.Surface.card)
            .overlay(alignment: .leading) {
                Rectangle().fill(tag.tint).frame(width: 4)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(DColor.Border.subtle, lineWidth: 1)
            )
            .dShadow(DShadow.medium)
        }
    }

    @ViewBuilder
    private func ruleCardRow(_ rule: Rule, tag: RuleTag) -> some View {
        let version = rule.versions?.first { $0.stateRaw == RuleVersionState.active.rawValue }
        let title = version.flatMap { coordinator?.decryptedBody(for: $0) } ?? "🔒"
        let desc = version.flatMap { coordinator?.decryptedDescription(for: $0) }
        Button {
            if isSelecting { toggleSelect(rule) } else { selectedRule = rule }
        } label: {
            HStack(spacing: 12) {
                if isSelecting {
                    Image(systemName: selectedIDs.contains(rule.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(selectedIDs.contains(rule.id) ? DColor.Brand.primary : DColor.Text.secondary)
                } else {
                    Circle().fill(tag.tint).frame(width: 9, height: 9)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(DType.body.weight(.semibold))
                        .foregroundStyle(DColor.Text.primary)
                        .lineLimit(2)
                    if let desc, !desc.isEmpty {
                        Text(desc)
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if !isSelecting {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DColor.Text.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func toggleSelect(_ rule: Rule) {
        if selectedIDs.contains(rule.id) {
            selectedIDs.remove(rule.id)
        } else {
            selectedIDs.insert(rule.id)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if isSelecting {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    isSelecting = false
                    selectedIDs = []
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if selectedIDs.count == displayableRules.count {
                        selectedIDs = []
                    } else {
                        selectedIDs = Set(displayableRules.map(\.id))
                    }
                } label: {
                    Text(selectedIDs.count == displayableRules.count ? "Deselect All" : "Select All")
                        .font(.subheadline)
                }
            }
            ToolbarItem(placement: .bottomBar) {
                Button(role: .destructive) {
                    showDeleteSelectedConfirm = true
                } label: {
                    Label("Delete (\(selectedIDs.count))", systemImage: "trash")
                        .foregroundStyle(selectedIDs.isEmpty ? Color.secondary : Color.red)
                }
                .disabled(selectedIDs.isEmpty)
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showingRecentlyDeleted = true } label: {
                        Label("Recently deleted", systemImage: "trash")
                    }
                    if !displayableRules.isEmpty {
                        Divider()
                        Button { isSelecting = true } label: {
                            Label("Select rules", systemImage: "checkmark.circle")
                        }
                        Button(role: .destructive) {
                            showDeleteAllConfirm = true
                        } label: {
                            Label("Delete all rules", systemImage: "trash")
                        }
                    }
                    Toggle("Show empty categories", isOn: $showEmptyTags)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingCreateSheet = true } label: { Image(systemName: "plus") }
                    .disabled(coordinator == nil)
            }
        }
    }

    // MARK: - Actions

    private func deleteAll() {
        Task {
            for rule in displayableRules {
                try? await coordinator?.deleteRule(rule)
            }
            isSelecting = false
            selectedIDs = []
        }
    }

    private func deleteSelected() {
        let toDelete = displayableRules.filter { selectedIDs.contains($0.id) }
        Task {
            for rule in toDelete {
                try? await coordinator?.deleteRule(rule)
            }
            isSelecting = false
            selectedIDs = []
        }
    }
}
