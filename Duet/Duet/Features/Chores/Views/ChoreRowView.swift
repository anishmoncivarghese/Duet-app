// Duet/Duet/Features/Chores/Views/ChoreRowView.swift
import SwiftUI

struct ChoreRowView: View {
    let instance: ChoreInstance
    let iAmPartnerA: Bool
    let myName: String
    let partnerName: String
    let onTap: () -> Void

    private var isMyTask: Bool { instance.assignedToPartnerA == iAmPartnerA }
    private var assigneeColor: Color { isMyTask ? .blue : .purple }
    private var difficulty: ChoreDifficulty { instance.difficulty }

    /// True when this chore's day has passed without completion — drives the amber
    /// "Pending" pill (shown both in the Overdue strip and when browsing past dates).
    private var isOverdue: Bool {
        guard !instance.isCompleted else { return false }
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        guard let todayUTC = utcCal.date(from: comps) else { return false }
        return instance.dueDate < todayUTC
    }

    /// "Wed 11"-style label for the day the chore was due (UTC calendar — matches dueDate storage).
    private static let dueDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.setLocalizedDateFormatFromTemplate("EEEd")
        return f
    }()
    private var dotColor: Color {
        switch difficulty {
        case .easy: .green
        case .medium: .orange
        case .hard: .red
        }
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                completionCircle
                VStack(alignment: .leading, spacing: 3) {
                    Text(instance.choreTitle)
                        .font(DType.body).fontWeight(.semibold)
                        .strikethrough(instance.isCompleted, color: DColor.Text.secondary)
                        .foregroundStyle(instance.isCompleted ? DColor.Text.secondary : DColor.Text.primary)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Circle().fill(dotColor).frame(width: 7, height: 7)
                        Text(difficulty.shortName)
                            .font(DType.caption).foregroundStyle(DColor.Text.secondary)
                        Text("·").font(DType.caption).foregroundStyle(DColor.Text.secondary)
                        HStack(spacing: 2) {
                            Image(systemName: "bolt.fill").font(.system(size: 10))
                            Text("\(difficulty.points) pts").font(DType.caption.weight(.semibold))
                        }
                        .foregroundStyle(instance.isCompleted ? .green : .orange)
                        if isOverdue {
                            // Compact one-liner (icon + day) — the longer "Pending · Thu 11"
                            // wrapped to two lines next to wider difficulty labels.
                            HStack(spacing: 3) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text(Self.dueDayFormatter.string(from: instance.dueDate))
                            }
                            .font(.caption2.weight(.bold))
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Color.orange.opacity(0.15), in: Capsule())
                        }
                    }
                }
                Spacer()
                assigneeAvatar
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .contentShape(Rectangle())
            .opacity(instance.isCompleted ? 0.65 : 1.0)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var completionCircle: some View {
        if instance.isCompleted {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.system(size: 26))
        } else {
            Circle()
                .stroke(DColor.Text.secondary.opacity(0.6), lineWidth: 1.5)
                .frame(width: 24, height: 24)
        }
    }

    /// Who the chore is assigned to — blue "you" icon, or the partner's initial in purple.
    /// An orange ring means it was claimed/done by the OTHER partner.
    private var assigneeAvatar: some View {
        ZStack {
            Circle().fill(assigneeColor).frame(width: 34, height: 34)
            Text(String((isMyTask ? myName : partnerName).prefix(1)).uppercased())
                .foregroundStyle(.white).font(.system(size: 15, weight: .bold))
        }
        .overlay(
            Circle().stroke(Color.orange, lineWidth: instance.isClaimedByOther ? 2 : 0)
        )
    }
}
