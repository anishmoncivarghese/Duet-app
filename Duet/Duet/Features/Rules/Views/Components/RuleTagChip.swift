import SwiftUI

extension RuleTag {
    /// Category accent colour, used for the chip, the left accent bar, and the row dot.
    var tint: Color {
        switch self {
        case .chores: .blue
        case .money: .green
        case .conflict: .red
        case .communication: .orange
        case .family: .purple
        case .intimacy: .pink
        case .misc: Color(.systemGray)
        }
    }

    /// SF Symbol shown in the category pill.
    var symbol: String {
        switch self {
        case .chores: "checklist"
        case .money: "dollarsign.circle.fill"
        case .conflict: "flame.fill"
        case .communication: "bubble.left.and.text.bubble.right.fill"
        case .family: "person.2.fill"
        case .intimacy: "heart.fill"
        case .misc: "tag.fill"
        }
    }
}

/// Small text-only chip (used in compact rows / home tiles).
struct RuleTagChip: View {
    let tag: RuleTag

    var body: some View {
        Text(tag.displayName)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tag.tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tag.tint.opacity(0.12), in: Capsule())
    }
}

/// Larger pill with an icon — the section header in the Rules index.
struct RuleCategoryPill: View {
    let tag: RuleTag

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: tag.symbol)
                .font(.caption.weight(.bold))
            Text(tag.displayName)
                .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(tag.tint)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(tag.tint.opacity(0.14), in: Capsule())
    }
}

#Preview {
    VStack(spacing: 12) {
        ForEach(RuleTag.allCases, id: \.self) { tag in
            HStack {
                RuleTagChip(tag: tag)
                RuleCategoryPill(tag: tag)
            }
        }
    }
    .padding()
}
