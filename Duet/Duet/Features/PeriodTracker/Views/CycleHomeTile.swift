// Duet/Duet/Duet/Features/PeriodTracker/Views/CycleHomeTile.swift
import SwiftUI

struct CycleHomeTile: View {
    let coordinator: CycleCoordinator
    /// true = render the tracker's own tile; false = partner-awareness tile.
    let showingOwn: Bool

    private let cal = Calendar.current
    private var ownerID: String {
        showingOwn ? coordinator.myUserID : coordinator.resolvedPartnerUserID
    }
    private var phase: CyclePhase? {
        guard !ownerID.isEmpty else { return nil }
        return coordinator.currentPhase(for: ownerID)
    }
    private var predictions: CyclePredictions? {
        guard !ownerID.isEmpty else { return nil }
        return coordinator.predictions(for: ownerID)
    }

    var body: some View {
        HStack(spacing: DSpacing.m) {
            Text(tileEmoji).font(.largeTitle)
            VStack(alignment: .leading, spacing: DSpacing.xxs) {
                Text("Period Tracker")
                    .font(DType.subheadline.weight(.semibold))
                    .foregroundStyle(DColor.Text.primary)
                if let phase {
                    Text("\(phase.displayName)\(dayString)")
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                }
                Text(subtitleLine)
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(DSpacing.m)
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var tileEmoji: String {
        showingOwn ? (phase?.emoji ?? "🌿") : "🌸"
    }

    private var dayString: String {
        guard let last = predictions?.lastPeriodStart else { return "" }
        let dayNum = (cal.dateComponents([.day], from: last, to: Date()).day ?? 0) + 1
        return " · Day \(dayNum)"
    }

    private var subtitleLine: String {
        if showingOwn {
            if let next = predictions?.predictedNextPeriod {
                let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: next).day ?? 0
                return days > 0 ? "Period in ~\(days) days" : "Period expected today"
            }
            return "Tap to log"
        } else {
            switch phase {
            case .follicular, .ovulatory: return "She's in a good week"
            case .menstrual:              return "Her period is here — be present"
            case .luteal:                 return "She may feel more tired"
            case .none:                   return "Tap to view"
            }
        }
    }
}
