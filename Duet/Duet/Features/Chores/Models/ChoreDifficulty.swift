// Duet/Duet/Features/Chores/Models/ChoreDifficulty.swift
import Foundation

enum ChoreDifficulty: String, CaseIterable, Identifiable {
    case easy
    case medium
    case hard

    var id: String { rawValue }

    var points: Int {
        switch self {
        case .easy: 5
        case .medium: 10
        case .hard: 25
        }
    }

    var displayName: String {
        switch self {
        case .easy: "Easy (5 pts)"
        case .medium: "Medium (10 pts)"
        case .hard: "Hard (25 pts)"
        }
    }

    /// Short label (no points) for the compact chore row.
    var shortName: String {
        switch self {
        case .easy: "Easy"
        case .medium: "Medium"
        case .hard: "Hard"
        }
    }
}
