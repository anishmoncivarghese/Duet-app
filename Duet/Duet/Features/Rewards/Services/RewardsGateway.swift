// Duet/Duet/Duet/Features/Rewards/Services/RewardsGateway.swift
import Foundation

struct RewardItemEnvelope: Equatable, Sendable {
    let id: UUID
    let title: String
    let cost: Int
    let iconName: String
    let isActive: Bool
    let sortOrder: Int
    let createdAt: Date
}

struct RewardRedemptionEnvelope: Equatable, Sendable {
    let id: UUID
    let itemTitle: String
    let iconName: String
    let cost: Int
    let isSpecialRequest: Bool
    let customText: String?
    let redeemedByPartnerA: Bool
    let statusRaw: String
    let redeemedAt: Date
    let fulfilledAt: Date?
}

struct RewardsChangesResult: Sendable {
    let items: [RewardItemEnvelope]
    let redemptions: [RewardRedemptionEnvelope]
    let deletedItemIDs: [UUID]
    let deletedRedemptionIDs: [UUID]
    let newToken: Data?
}

protocol RewardsGateway: Sendable {
    func saveItem(_ env: RewardItemEnvelope) async throws
    func deleteItem(id: UUID) async throws
    /// `fulfilling`: false = redeemer (owns content fields), true = fulfiller (owns status/fulfilledAt).
    func saveRedemption(_ env: RewardRedemptionEnvelope, fulfilling: Bool) async throws
    func fetchChanges(since: Data?) async throws -> RewardsChangesResult
    func ensureSubscription() async throws
}
