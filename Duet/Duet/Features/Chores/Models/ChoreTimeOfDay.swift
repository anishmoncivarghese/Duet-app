// Duet/Duet/Features/Chores/Models/ChoreTimeOfDay.swift
import Foundation

enum ChoreTimeOfDay: String, CaseIterable, Identifiable {
    case morning
    case afternoon
    case evening
    case anytime

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .morning: "Morning"
        case .afternoon: "Afternoon"
        case .evening: "Evening"
        case .anytime: "Anytime"
        }
    }

    var sortOrder: Int {
        switch self {
        case .morning: 0
        case .afternoon: 1
        case .evening: 2
        case .anytime: 3
        }
    }

    /// SF Symbol shown beside the section header in the chores list.
    var iconName: String {
        switch self {
        case .morning: "sunrise.fill"
        case .afternoon: "sun.max.fill"
        case .evening: "moon.fill"
        case .anytime: "clock.fill"
        }
    }
}
