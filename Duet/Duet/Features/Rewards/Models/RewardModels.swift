// Duet/Duet/Duet/Features/Rewards/Models/RewardModels.swift
import Foundation
import SwiftData

@Model final class RewardItem {
    var id: UUID = UUID()
    var title: String = ""
    var cost: Int = 0
    var iconName: String = "gift.fill"
    var isActive: Bool = true
    var sortOrder: Int = 0
    var createdAt: Date = Date()
    init() {}
}

@Model final class RewardRedemption {
    var id: UUID = UUID()
    var itemTitle: String = ""
    var iconName: String = "gift.fill"
    var cost: Int = 0
    var isSpecialRequest: Bool = false
    var customText: String?
    var redeemedByPartnerA: Bool = true
    var statusRaw: String = RedemptionStatus.pending.rawValue
    var redeemedAt: Date = Date()
    var fulfilledAt: Date?
    init() {}

    var status: RedemptionStatus { RedemptionStatus(rawValue: statusRaw) ?? .pending }
    var isFulfilled: Bool { status == .fulfilled }
}

enum RedemptionStatus: String, Sendable { case pending, fulfilled, declined }
