// Duet/Duet/Features/Rules/Views/RulesByTagView.swift
import SwiftData
import SwiftUI

struct RulesByTagView: View {
    @Environment(RulesCoordinator.self) private var coordinator: RulesCoordinator?
    @Environment(\.dismiss) private var dismiss
    @Query private var allRules: [Rule]
    let tag: RuleTag
    @State private var showingCreateSheet = false

    init(tag: RuleTag) {
        self.tag = tag
        let raw = tag.rawValue
        _allRules = Query(
            filter: #Predicate<Rule> { $0.tagRaw == raw && $0.deletedAt == nil },
            sort: \Rule.createdAt, order: .reverse
        )
    }

    var body: some View {
        NavigationStack {
            List {
                if allRules.isEmpty {
                    ContentUnavailableView(
                        "No \(tag.displayName) rules yet",
                        systemImage: "doc.text",
                        description: Text("Set an agreement together.")
                    )
                    .listRowBackground(Color.clear)
                } else {
                    ForEach(allRules) { rule in
                        RuleRowView(rule: rule)
                    }
                }
            }
            .navigationTitle(tag.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingCreateSheet = true } label: { Image(systemName: "plus") }
                        .disabled(coordinator == nil)
                }
            }
            .sheet(isPresented: $showingCreateSheet) {
                CreateRuleSheet(preselectedTag: tag)
            }
        }
    }
}

// MARK: - Private subviews

/// Compact rule row for list display.
private struct RuleRowView: View {
    @Environment(RulesCoordinator.self) private var coordinator: RulesCoordinator?
    let rule: Rule

    private var activeVersion: RuleVersion? {
        rule.versions?.first(where: { $0.stateRaw == RuleVersionState.active.rawValue })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let version = activeVersion {
                Text(coordinator?.decryptedBody(for: version) ?? "🔒")
                    .lineLimit(2)
                    .font(.body)
            }
            HStack {
                RuleTagChip(tag: RuleTag(rawValue: rule.tagRaw) ?? .misc)
                if activeVersion != nil {
                    RuleStatusPill(state: .active)
                }
            }
        }
        .padding(.vertical, 2)
    }
}
