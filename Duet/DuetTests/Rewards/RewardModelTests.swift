// Duet/Duet/DuetTests/Rewards/RewardModelTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct RewardModelTests {
    @Test func itemDefaults() {
        let i = RewardItem()
        #expect(i.title == "")
        #expect(i.cost == 0)
        #expect(i.isActive)
        #expect(i.iconName == "gift.fill")
    }

    @Test func redemptionDefaults() {
        let r = RewardRedemption()
        #expect(r.status == .pending)
        #expect(r.isFulfilled == false)
        #expect(r.isSpecialRequest == false)
        #expect(r.customText == nil)
    }

    @Test func statusRoundTrips() {
        let r = RewardRedemption()
        r.statusRaw = RedemptionStatus.fulfilled.rawValue
        #expect(r.isFulfilled)
    }

    @Test func insertsIntoContainer() throws {
        let ctx = ModelContext(sharedRewardsTestContainer)
        try ctx.delete(model: RewardItem.self)
        let i = RewardItem(); i.title = "Back rub"; i.cost = 20
        ctx.insert(i); try ctx.save()
        #expect(try ctx.fetch(FetchDescriptor<RewardItem>()).count == 1)
    }
}
