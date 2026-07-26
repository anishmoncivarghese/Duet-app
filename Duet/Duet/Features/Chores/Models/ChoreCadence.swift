// Duet/Duet/Features/Chores/Models/ChoreCadence.swift
import Foundation

enum ChoreCadence: String, CaseIterable, Identifiable {
    case daily
    case alternatingDays
    case weekly
    case monthly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .daily: "Daily"
        case .alternatingDays: "Alt. days"
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        }
    }
}
