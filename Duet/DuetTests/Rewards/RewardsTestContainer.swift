// Duet/Duet/DuetTests/Rewards/RewardsTestContainer.swift
@testable import Duet
import Foundation
import SwiftData

let sharedRewardsTestContainer: ModelContainer = {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    do {
        return try ModelContainer(for: RewardItem.self, RewardRedemption.self, PointsLedgerEntry.self, configurations: config)
    } catch {
        fatalError("Rewards test ModelContainer failed: \(error)")
    }
}()
