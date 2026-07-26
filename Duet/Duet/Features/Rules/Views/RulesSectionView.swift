// Duet/Duet/Features/Rules/Views/RulesSectionView.swift
import SwiftData
import SwiftUI

struct RulesSectionView: View {
    @Environment(RulesCoordinator.self) private var coordinator: RulesCoordinator?
    @Query(filter: #Predicate<Rule> { $0.deletedAt == nil },
           sort: \Rule.createdAt, order: .reverse)
    private var activeRules: [Rule]
    @Query(
        filter: #Predicate<RuleVersion> { $0.stateRaw == "proposed" },
        sort: \RuleVersion.proposedAt, order: .reverse
    )
    private var allProposed: [RuleVersion]

    private var draftsAwaitingMe: [RuleVersion] {
        guard let me = coordinator?.myUserRecordNamePublic else { return [] }
        return allProposed.filter { $0.proposedByUserRecordName != me }
    }

    var body: some View {
        Section {
            if activeRules.isEmpty && draftsAwaitingMe.isEmpty {
                emptyState
            } else {
                // Top 2 drafts awaiting me
                ForEach(draftsAwaitingMe.prefix(2)) { version in
                    // NavigationLink destination: RulesIndexView (stable) — user taps through
                    // to the specific rule from there. Direct link to RuleDetailView would
                    // eagerly construct it with @Query before the view is in the hierarchy.
                    NavigationLink(destination: RulesIndexView()) {
                        draftRow(version)
                    }
                }

                // View all row — NavigationLink is stable inside List rows (no @State needed)
                NavigationLink(destination: RulesIndexView()) {
                    HStack {
                        Text("View all rules")
                        Spacer()
                        Text("\(activeRules.count)")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            HStack {
                Text("Rules")
                if !draftsAwaitingMe.isEmpty {
                    Text("\(draftsAwaitingMe.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange, in: Capsule())
                }
                Spacer()
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Set your first rule together.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            NavigationLink(destination: RulesIndexView()) {
                Text("+ Propose a rule")
                    .font(.subheadline)
            }
            .disabled(coordinator == nil)
        }
        .listRowBackground(Color.clear)
    }

    @ViewBuilder
    private func draftRow(_ version: RuleVersion) -> some View {
        let tag = RuleTag(rawValue: version.ruleTagRaw) ?? .misc
        let body = coordinator?.decryptedBody(for: version) ?? "🔒"
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                RuleTagChip(tag: tag)
                Text(body)
                    .font(.subheadline)
                    .lineLimit(2)
                    .foregroundStyle(.primary)
            }
            Spacer()
            Text("⏳ awaiting you")
                .font(.caption)
                .foregroundStyle(.orange)
        }
        .padding(.vertical, 2)
    }
}
