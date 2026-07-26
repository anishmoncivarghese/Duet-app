// Duet/Duet/Duet/Features/Friction/Views/FrictionVisual.swift
import SwiftUI

/// Presentational styling for Friction's topics and severities. View-layer only —
/// the model (`ConflictTopic`, `ConflictSeverity`) is left untouched.
extension ConflictTopic {
    var tint: Color {
        switch self {
        case .money:         .teal
        case .chores:        .green
        case .family:        .indigo
        case .timeTogether:  .blue
        case .communication: .purple
        case .intimacy:      .pink
        case .other:         .orange
        }
    }
}

extension ConflictSeverity {
    /// Number of filled dots (1…3) shown in the row / detail meta line.
    var dotCount: Int {
        switch self { case .minor: 1; case .fight: 2; case .serious: 3 }
    }
    var tint: Color {
        switch self { case .minor: .mint; case .fight: .orange; case .serious: .red }
    }
}

extension ConflictTrigger {
    var tint: Color {
        switch self {
        case .tired:            .purple
        case .hungry:           .orange
        case .stressed:         .red
        case .miscommunication: .blue
        case .other:            .gray
        }
    }
}

extension ConflictMood {
    var tint: Color {
        switch self { case .closer: .green; case .okay: .orange; case .stillHurt: .red }
    }
}

/// Rounded-square tinted topic icon badge used in the Friction list, detail and insights.
struct FrictionTopicBadge: View {
    let topic: ConflictTopic
    var size: CGFloat = 44

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(topic.tint.opacity(0.16))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: topic.systemImage)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(topic.tint)
            }
    }
}

/// Three-dot severity indicator (filled dots = severity level, tinted by severity).
struct SeverityDots: View {
    let severity: ConflictSeverity
    var dotSize: CGFloat = 7

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(i < severity.dotCount ? severity.tint : DColor.Border.subtle)
                    .frame(width: dotSize, height: dotSize)
            }
        }
    }
}

/// Small "Awaiting partner" pill used on open conflicts that have no partner side yet.
struct AwaitingPartnerPill: View {
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "hourglass")
                .font(.system(size: 11, weight: .semibold))
            Text("Awaiting partner")
                .font(DType.caption.weight(.semibold))
        }
        .foregroundStyle(.orange)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.orange.opacity(0.14), in: Capsule())
    }
}
