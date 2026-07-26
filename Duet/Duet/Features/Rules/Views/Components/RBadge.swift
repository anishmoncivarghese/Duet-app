// Duet/Duet/Features/Rules/Views/Components/RBadge.swift
import SwiftData
import SwiftUI

/// Reusable "R" toolbar badge for domain modules. Shows active-rule count for the given tag.
/// Tapping opens a bottom sheet with rules filtered to that tag.
struct RBadge: View {
    @Environment(RulesCoordinator.self) private var coordinator: RulesCoordinator?
    @Query private var tagRules: [Rule]
    let tag: RuleTag
    @State private var showingSheet = false

    init(tag: RuleTag) {
        self.tag = tag
        let raw = tag.rawValue
        _tagRules = Query(
            filter: #Predicate<Rule> { $0.tagRaw == raw && $0.deletedAt == nil }
        )
    }

    var body: some View {
        Button {
            showingSheet = true
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "r.circle.fill")
                    .foregroundStyle(.purple)
                    .font(.title3)
                if !tagRules.isEmpty {
                    Text("\(tagRules.count)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(3)
                        .background(Color.purple, in: Circle())
                        .offset(x: 6, y: -6)
                }
            }
        }
        .sheet(isPresented: $showingSheet) {
            RulesByTagView(tag: tag)
                .presentationDetents([.medium, .large])
        }
    }
}

#Preview {
    RBadge(tag: .chores)
        .padding()
}
