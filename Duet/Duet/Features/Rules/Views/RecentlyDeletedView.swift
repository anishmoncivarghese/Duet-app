// Duet/Duet/Features/Rules/Views/RecentlyDeletedView.swift
import SwiftData
import SwiftUI

struct RecentlyDeletedView: View {
    @Environment(RulesCoordinator.self) private var coordinator: RulesCoordinator?
    @Query(
        filter: #Predicate<Rule> { $0.deletedAt != nil },
        sort: \Rule.deletedAt, order: .reverse
    )
    private var deletedRules: [Rule]

    private let graceDays = 30

    private var withinGrace: [Rule] {
        let cutoff = Date(timeIntervalSinceNow: -TimeInterval(graceDays * 86400))
        return deletedRules.filter { ($0.deletedAt ?? .distantPast) > cutoff }
    }

    var body: some View {
        List {
            if withinGrace.isEmpty {
                ContentUnavailableView(
                    "Nothing here",
                    systemImage: "trash",
                    description: Text("Deleted rules appear here for \(graceDays) days.")
                )
                .listRowBackground(Color.clear)
            } else {
                Text("Items here are kept for \(graceDays) days, then permanently deleted.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)

                ForEach(withinGrace) { rule in
                    ruleRow(rule)
                }
            }
        }
        .navigationTitle("Recently deleted")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func ruleRow(_ rule: Rule) -> some View {
        let tag = RuleTag(rawValue: rule.tagRaw) ?? .misc
        let deletedAt = rule.deletedAt ?? Date()
        let hardDeleteAt = Calendar.current.date(byAdding: .day, value: graceDays, to: deletedAt) ?? deletedAt
        let daysLeft = Calendar.current.dateComponents([.day], from: Date(), to: hardDeleteAt).day ?? 0

        HStack {
            VStack(alignment: .leading, spacing: 4) {
                RuleTagChip(tag: tag)
                Text("Deleted \(deletedAt.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Hard-delete in \(max(0, daysLeft)) day\(daysLeft == 1 ? "" : "s")")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Recover") {
                guard let coord = coordinator else { return }
                Task { try? await coord.undelete(rule) }
            }
            .buttonStyle(.bordered)
            .tint(.green)
        }
    }
}
