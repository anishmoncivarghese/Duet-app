// Duet/Duet/Duet/Features/Rewards/Services/RewardsSeed.swift
import Foundation

enum RewardsSeed {
    struct Preset { let id: UUID; let title: String; let cost: Int; let icon: String; let order: Int }

    static let presets: [Preset] = [
        Preset(id: UUID(uuidString: "5EEDA001-0000-0000-0000-000000000001")!, title: "Coffee run", cost: 100, icon: "cup.and.saucer.fill", order: 0),
        Preset(id: UUID(uuidString: "5EEDA001-0000-0000-0000-000000000002")!, title: "You pick the movie", cost: 110, icon: "film.fill", order: 1),
        Preset(id: UUID(uuidString: "5EEDA001-0000-0000-0000-000000000003")!, title: "Pick the playlist", cost: 150, icon: "music.note", order: 2),
        Preset(id: UUID(uuidString: "5EEDA001-0000-0000-0000-000000000004")!, title: "I'll do your chore", cost: 120, icon: "checkmark.circle.fill", order: 3),
        Preset(id: UUID(uuidString: "5EEDA001-0000-0000-0000-000000000005")!, title: "You pick the restaurant", cost: 110, icon: "fork.knife", order: 4),
        Preset(id: UUID(uuidString: "5EEDA001-0000-0000-0000-000000000006")!, title: "Sleep in — I handle the morning", cost: 130, icon: "bed.double.fill", order: 5),
    ]

    /// Original (too-low) default costs, kept so a one-time migration can bump existing
    /// menus to the new costs WITHOUT clobbering a price the user changed via Edit.
    static let originalCostByID: [UUID: Int] = [
        UUID(uuidString: "5EEDA001-0000-0000-0000-000000000001")!: 20,
        UUID(uuidString: "5EEDA001-0000-0000-0000-000000000002")!: 15,
        UUID(uuidString: "5EEDA001-0000-0000-0000-000000000003")!: 30,
        UUID(uuidString: "5EEDA001-0000-0000-0000-000000000004")!: 25,
        UUID(uuidString: "5EEDA001-0000-0000-0000-000000000005")!: 15,
        UUID(uuidString: "5EEDA001-0000-0000-0000-000000000006")!: 25,
    ]

    static let specialRequestCost = 1000
}
