import SwiftData
import SwiftUI

struct RuleDetailView: View {
    @Environment(RulesCoordinator.self) private var coordinator: RulesCoordinator?
    let rule: Rule

    @Query private var activeVersions: [RuleVersion]
    @Query private var historyVersions: [RuleVersion]

    @State private var showingEditSheet = false
    @State private var showingDeleteConfirm = false
    @State private var errorMessage: String?

    init(rule: Rule) {
        self.rule = rule
        let ruleID = rule.id
        let active = RuleVersionState.active.rawValue
        _activeVersions = Query(
            filter: #Predicate<RuleVersion> { $0.ruleID == ruleID && $0.stateRaw == active }
        )
        _historyVersions = Query(
            filter: #Predicate<RuleVersion> { $0.ruleID == ruleID && $0.stateRaw != active },
            sort: \RuleVersion.proposedAt, order: .reverse
        )
    }

    private var activeVersion: RuleVersion? { activeVersions.first }

    var body: some View {
        List {
            if rule.deletedAt != nil {
                Section { deletionBanner }
                    .listRowBackground(DColor.Surface.card)
            }

            if let active = activeVersion, rule.deletedAt == nil {
                Section("Rule") {
                    activeBlock(active)
                }
                .listRowBackground(DColor.Surface.card)
            }

            if !historyVersions.isEmpty {
                Section {
                    ForEach(historyVersions) { version in
                        RuleVersionRow(version: version, coordinator: coordinator)
                    }
                } header: {
                    Text("History · \(historyVersions.count) prior versions")
                }
                .listRowBackground(DColor.Surface.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(DColor.Surface.base)
        .navigationTitle(RuleTag(rawValue: rule.tagRaw)?.displayName ?? "Rule")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await coordinator?.handleIncomingZoneChange()
        }
        .toolbar {
            if rule.deletedAt == nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(role: .destructive) {
                            showingDeleteConfirm = true
                        } label: {
                            Label("Delete this rule", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .disabled(coordinator == nil)
                }
            }
        }
        .confirmationDialog("Delete this rule?",
                            isPresented: $showingDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                guard let coord = coordinator else { return }
                Task {
                    do {
                        try await coord.deleteRule(rule)
                    } catch {
                        errorMessage = String(describing: error)
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Error", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .sheet(isPresented: $showingEditSheet) {
            if let active = activeVersion {
                EditRuleSheet(
                    rule: rule,
                    currentBody: coordinator?.decryptedBody(for: active) ?? "",
                    currentDescription: coordinator?.decryptedDescription(for: active)
                )
            }
        }
    }

    @ViewBuilder
    private var deletionBanner: some View {
        if let deletedAt = rule.deletedAt {
            let recoverBy = Calendar.current.date(byAdding: .day, value: 30, to: deletedAt) ?? deletedAt
            VStack(alignment: .leading, spacing: 8) {
                Label("Deleted \(deletedAt.formatted(date: .abbreviated, time: .omitted))", systemImage: "trash")
                    .foregroundStyle(.red)
                Text("Recoverable until \(recoverBy.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Recover") {
                    Task { try? await coordinator?.undelete(rule) }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private func activeBlock(_ version: RuleVersion) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(coordinator?.decryptedBody(for: version) ?? "🔒")
                .font(.body)
            if let desc = coordinator?.decryptedDescription(for: version), !desc.isEmpty {
                Text(desc)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text("Added by \(version.proposedByDisplayName) · \(version.proposedAt.formatted(date: .abbreviated, time: .omitted))")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Edit") { showingEditSheet = true }
                .font(.callout)
                .buttonStyle(.bordered)
                .disabled(coordinator == nil)
        }
        .padding(.vertical, 4)
    }
}

struct RuleVersionRow: View {
    let version: RuleVersion
    let coordinator: RulesCoordinator?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Superseded")
                    .font(.caption2)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.secondary.opacity(0.15), in: Capsule())
                    .foregroundStyle(.secondary)
                Spacer()
                Text(version.proposedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(coordinator?.decryptedBody(for: version) ?? "🔒")
                .font(.footnote)
                .lineLimit(2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}
