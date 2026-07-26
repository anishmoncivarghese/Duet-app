// Duet/Duet/Duet/Features/PeriodTracker/Views/CyclePhaseVisual.swift
import SwiftUI

/// Presentational styling for cycle phases — view-layer only, the `CyclePhase`
/// model is left untouched.
extension CyclePhase {
    var tint: Color {
        switch self {
        case .menstrual:  Color(red: 0.84, green: 0.22, blue: 0.34)
        case .follicular: .green
        case .ovulatory:  .teal
        case .luteal:     .purple
        }
    }

    /// SF symbol shown in the phase pill.
    var pillIcon: String {
        switch self {
        case .menstrual:  "drop.fill"
        case .follicular: "leaf.fill"
        case .ovulatory:  "sparkles"
        case .luteal:     "moon.fill"
        }
    }

    var pillLabel: String { "\(displayName) phase" }

    /// Warm, second-person headline for the hero card.
    var headline: String {
        switch self {
        case .menstrual:  "You're on your period"
        case .follicular: "Energy on the rise"
        case .ovulatory:  "You're ovulating"
        case .luteal:     "Winding down"
        }
    }
}

extension FlowIntensity {
    /// Number of filled drops (out of 3) shown on the flow tile.
    var dropCount: Int {
        switch self { case .spotting: 1; case .light: 1; case .medium: 2; case .heavy: 3 }
    }
}
