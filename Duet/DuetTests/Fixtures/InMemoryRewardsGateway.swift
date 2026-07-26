// Duet/Duet/DuetTests/Fixtures/InMemoryRewardsGateway.swift
@testable import Duet
import Foundation

actor InMemoryRewardsGateway: RewardsGateway {
    private(set) var items: [UUID: RewardItemEnvelope] = [:]
    private(set) var redemptions: [UUID: RewardRedemptionEnvelope] = [:]
    private(set) var deletedItemIDs: [UUID] = []
    private(set) var subscriptionEnsured = false
    private(set) var lastFulfillingFlag = false

    func saveItem(_ env: RewardItemEnvelope) async throws { items[env.id] = env }
    func deleteItem(id: UUID) async throws { items.removeValue(forKey: id); deletedItemIDs.append(id) }
    func saveRedemption(_ env: RewardRedemptionEnvelope, fulfilling: Bool) async throws {
        lastFulfillingFlag = fulfilling
        redemptions[env.id] = env
    }
    func fetchChanges(since: Data?) async throws -> RewardsChangesResult {
        RewardsChangesResult(items: Array(items.values), redemptions: Array(redemptions.values),
                             deletedItemIDs: deletedItemIDs, deletedRedemptionIDs: [], newToken: nil)
    }
    func ensureSubscription() async throws { subscriptionEnsured = true }
    func seedItem(_ env: RewardItemEnvelope) { items[env.id] = env }
    func seedRedemption(_ env: RewardRedemptionEnvelope) { redemptions[env.id] = env }
}
