@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct WalletBreakdownTests {
    private func make(iAmPartnerA: Bool = true) throws -> (RewardsCoordinator, ModelContext) {
        let ctx = ModelContext(sharedRewardsTestContainer)
        try ctx.delete(model: RewardItem.self)
        try ctx.delete(model: RewardRedemption.self)
        try ctx.delete(model: PointsLedgerEntry.self)
        let c = RewardsCoordinator(modelContext: ctx, gateway: InMemoryRewardsGateway(),
                                   iAmPartnerA: iAmPartnerA, partnerDisplayName: "Teenu")
        return (c, ctx)
    }

    private func earn(_ ctx: ModelContext, partnerA: Bool, _ pts: Int,
                      title: String = "Chore", at: Date = Date(), bonus: Bool = false) throws {
        ctx.insert(PointsLedgerEntry(earnedByPartnerA: partnerA, points: pts,
                                     choreTitle: title, isBonus: bonus, earnedAt: at))
        try ctx.save()
    }

    private func redeem(_ ctx: ModelContext, partnerA: Bool, cost: Int,
                        title: String = "Back rub", at: Date = Date(),
                        special: Bool = false, custom: String? = nil) throws {
        let r = RewardRedemption()
        r.cost = cost; r.redeemedByPartnerA = partnerA; r.itemTitle = title
        r.redeemedAt = at; r.isSpecialRequest = special; r.customText = custom
        ctx.insert(r); try ctx.save()
    }

    @Test func netEqualsWallet() throws {
        let (c, ctx) = try make(iAmPartnerA: true)
        try earn(ctx, partnerA: true, 50)
        try earn(ctx, partnerA: true, 30)
        try redeem(ctx, partnerA: true, cost: 20)
        let bd = c.breakdown(forPartnerA: true)
        #expect(bd.totalEarned == 80)
        #expect(bd.totalRedeemed == 20)
        #expect(bd.net == 60)
        #expect(bd.net == c.wallet(forPartnerA: true))
    }

    @Test func entriesAreReverseChronological() throws {
        let (c, ctx) = try make()
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        let t1 = Date(timeIntervalSince1970: 2_000_000)
        let t2 = Date(timeIntervalSince1970: 3_000_000)
        try earn(ctx, partnerA: true, 10, at: t0)
        try redeem(ctx, partnerA: true, cost: 5, at: t2)
        try earn(ctx, partnerA: true, 7, at: t1)
        let dates = c.breakdown(forPartnerA: true).entries.map(\.date)
        #expect(dates == [t2, t1, t0])
    }

    @Test func signsAreCorrect() throws {
        let (c, ctx) = try make()
        try earn(ctx, partnerA: true, 15)
        try redeem(ctx, partnerA: true, cost: 8)
        let bd = c.breakdown(forPartnerA: true)
        #expect(bd.entries.first { $0.kind == .earn }?.signedPoints == 15)
        #expect(bd.entries.first { $0.kind == .redeem }?.signedPoints == -8)
    }

    @Test func emptyLedgerYieldsZeroNetAndNoEntries() throws {
        let (c, _) = try make()
        let bd = c.breakdown(forPartnerA: true)
        #expect(bd.entries.isEmpty)
        #expect(bd.net == 0)
        #expect(bd.net == c.wallet(forPartnerA: true))
    }

    @Test func redemptionsOnlyGivesNegativeNet() throws {
        let (c, ctx) = try make()
        try redeem(ctx, partnerA: true, cost: 20)
        let bd = c.breakdown(forPartnerA: true)
        #expect(bd.totalEarned == 0)
        #expect(bd.net == -20)
        #expect(bd.entries.count == 1)
        #expect(bd.entries.first?.kind == .redeem)
    }

    @Test func partnerScopingIsolatesEntries() throws {
        let (c, ctx) = try make(iAmPartnerA: true)
        try earn(ctx, partnerA: true, 10)
        try earn(ctx, partnerA: false, 99)
        try redeem(ctx, partnerA: false, cost: 9)
        let a = c.breakdown(forPartnerA: true)
        #expect(a.totalEarned == 10)
        #expect(a.entries.allSatisfy { $0.kind == .earn })
        #expect(a.net == c.wallet(forPartnerA: true))
        let b = c.breakdown(forPartnerA: false)
        #expect(b.totalEarned == 99)
        #expect(b.totalRedeemed == 9)
        #expect(b.net == c.wallet(forPartnerA: false))
    }

    @Test func specialRequestTitleUsesCustomText() throws {
        let (c, ctx) = try make()
        try redeem(ctx, partnerA: true, cost: 1000, title: "Special Request", special: true, custom: "spa day")
        let bd = c.breakdown(forPartnerA: true)
        #expect(bd.entries.first?.title == "spa day")
        #expect(bd.entries.first?.isSpecialRequest == true)
    }

    @Test func bonusFlagPreserved() throws {
        let (c, ctx) = try make()
        try earn(ctx, partnerA: true, 5, title: "Journal streak", bonus: true)
        #expect(c.breakdown(forPartnerA: true).entries.first?.isBonus == true)
    }
}
