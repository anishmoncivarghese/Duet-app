// Duet/Duet/DuetTests/Rewards/RewardsCoordinatorTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct RewardsCoordinatorTests {
    private func make(iAmPartnerA: Bool = true) throws -> (RewardsCoordinator, InMemoryRewardsGateway, ModelContext) {
        let ctx = ModelContext(sharedRewardsTestContainer)
        try ctx.delete(model: RewardItem.self)
        try ctx.delete(model: RewardRedemption.self)
        try ctx.delete(model: PointsLedgerEntry.self)
        let gw = InMemoryRewardsGateway()
        let c = RewardsCoordinator(modelContext: ctx, gateway: gw, iAmPartnerA: iAmPartnerA, partnerDisplayName: "Teenu")
        return (c, gw, ctx)
    }

    private func earn(_ ctx: ModelContext, partnerA: Bool, _ pts: Int) throws {
        ctx.insert(PointsLedgerEntry(earnedByPartnerA: partnerA, points: pts, choreTitle: "Chore"))
        try ctx.save()
    }

    @Test func seedIsDeterministicAndIdempotent() throws {
        let (c, _, ctx) = try make()
        try c.seedIfNeeded()
        try c.seedIfNeeded()
        #expect(try ctx.fetch(FetchDescriptor<RewardItem>()).count == RewardsSeed.presets.count)
    }

    @Test func walletIsEarnedMinusRedeemed() throws {
        let (c, _, ctx) = try make(iAmPartnerA: true)
        try earn(ctx, partnerA: true, 50)
        try earn(ctx, partnerA: true, 30)
        #expect(c.myWallet() == 80)
        let red = RewardRedemption(); red.cost = 20; red.redeemedByPartnerA = true
        ctx.insert(red); try ctx.save()
        #expect(c.myWallet() == 60)
    }

    @Test func redeemRejectedWhenInsufficient() async throws {
        let (c, _, _) = try make()
        await #expect(throws: RewardsError.self) {
            _ = try await c.redeem(itemTitle: "Back rub", iconName: "x", cost: 20)
        }
    }

    @Test func redeemCreatesPendingAndDropsWallet() async throws {
        let (c, gw, ctx) = try make(iAmPartnerA: true)
        try earn(ctx, partnerA: true, 50)
        let r = try await c.redeem(itemTitle: "Back rub", iconName: "hand.raised.fill", cost: 20)
        #expect(r.status == .pending)
        #expect(r.redeemedByPartnerA == true)
        #expect(c.myWallet() == 30)
        #expect(await gw.redemptions[r.id] != nil)
        #expect(try ctx.fetch(FetchDescriptor<PointsLedgerEntry>()).count == 1)
    }

    @Test func declineRefundsTheHeldPoints() async throws {
        let (c, _, ctx) = try make(iAmPartnerA: true)
        try earn(ctx, partnerA: true, 50)
        let r = try await c.redeem(itemTitle: "Back rub", iconName: "hand.raised.fill", cost: 20)
        #expect(c.myWallet() == 30)        // points held while pending
        try await c.decline(r)
        #expect(r.status == .declined)
        #expect(c.myWallet() == 50)        // refunded — back to full
    }

    @Test func approveKeepsPointsSpent() async throws {
        let (c, _, ctx) = try make(iAmPartnerA: true)
        try earn(ctx, partnerA: true, 50)
        let r = try await c.redeem(itemTitle: "Back rub", iconName: "hand.raised.fill", cost: 20)
        try await c.fulfill(r)             // approve
        #expect(r.status == .fulfilled)
        #expect(c.myWallet() == 30)        // stays spent
    }

    @Test func specialRequestRequiresCost() async throws {
        let (c, _, ctx) = try make(iAmPartnerA: true)
        let cost = RewardsSeed.specialRequestCost
        try earn(ctx, partnerA: true, cost - 10)   // not enough to afford
        await #expect(throws: RewardsError.self) { _ = try await c.sendSpecialRequest(text: "spa day") }
        try earn(ctx, partnerA: true, 20)          // now cost + 10
        let r = try await c.sendSpecialRequest(text: "spa day")
        #expect(r.isSpecialRequest)
        #expect(r.cost == cost)
        #expect(r.customText == "spa day")
        #expect(c.myWallet() == 10)
    }

    @Test func fulfillFlipsStatusNoWalletChange() async throws {
        let (c, gw, ctx) = try make(iAmPartnerA: false)
        let red = RewardRedemption(); red.cost = 20; red.redeemedByPartnerA = true; red.itemTitle = "Back rub"
        ctx.insert(red); try ctx.save()
        try await c.fulfill(red)
        #expect(red.isFulfilled)
        #expect(red.fulfilledAt != nil)
        #expect(await gw.lastFulfillingFlag == true)
    }

    @Test func pendingToFulfillVsWaiting() async throws {
        let (c, _, ctx) = try make(iAmPartnerA: true)
        let mine = RewardRedemption(); mine.redeemedByPartnerA = true; ctx.insert(mine)
        let theirs = RewardRedemption(); theirs.redeemedByPartnerA = false; ctx.insert(theirs)
        try ctx.save()
        #expect(try c.requestsToFulfill().count == 1)
        #expect(try c.requestsWaitingOnPartner().count == 1)
    }

    @Test func logGhostRewardItemsNeverDeletesAnything() async throws {
        let (c, gw, ctx) = try make()
        let ghost = RewardItem()
        let real = RewardItem()
        real.title = "Coffee run"
        ctx.insert(ghost)
        ctx.insert(real)
        try ctx.save()

        c.logGhostRewardItems()

        #expect(try ctx.fetch(FetchDescriptor<RewardItem>()).count == 2)
        #expect(await gw.deletedItemIDs.isEmpty)
        #expect(try c.menu().count == 1)
    }

    @Test func menuRendersDuplicateIDRowsOnceWithoutDeletingAnything() async throws {
        // Mirror resets can leave several rows sharing one id. They must be display-
        // deduped, NEVER deleted — locally deleting a duplicate was proven to cloud-
        // delete the real record for both partners (issues.md 2026-07-05 dev-run).
        let (c, gw, ctx) = try make()
        let sharedID = UUID()
        let original = RewardItem()
        original.id = sharedID; original.title = "Coffee run"; original.cost = 100
        let duplicate = RewardItem()
        duplicate.id = sharedID; duplicate.title = "Coffee run"; duplicate.cost = 100
        let unrelated = RewardItem()
        unrelated.title = "Pick the playlist"
        ctx.insert(original); ctx.insert(duplicate); ctx.insert(unrelated)
        try ctx.save()

        let menu = try c.menu()

        #expect(menu.count == 2)                                        // one Coffee run, one playlist
        #expect(menu.filter { $0.id == sharedID }.count == 1)
        #expect(try ctx.fetch(FetchDescriptor<RewardItem>()).count == 3) // rows all still exist
        #expect(await gw.deletedItemIDs.isEmpty)                         // and no CloudKit delete
    }

    @Test func duplicateLedgerRowsCountOnceInWalletAndMonthAndBreakdown() throws {
        // Mirror resets can leave several PointsLedgerEntry rows sharing one id
        // (SwiftData can't enforce uniqueness with CloudKit attached). Totals must
        // display-dedupe by id — NEVER delete the duplicate rows (cardinal rule).
        let (c, _, ctx) = try make(iAmPartnerA: true)
        let sharedID = UUID()
        for _ in 0..<2 {
            let e = PointsLedgerEntry(
                id: sharedID, earnedByPartnerA: true, points: 10, choreTitle: "Tea",
                monthKey: PointsLedgerEntry.currentMonthKey())
            ctx.insert(e)
        }
        try ctx.save()

        #expect(c.wallet(forPartnerA: true) == 10)          // not 20
        #expect(c.earnedThisMonth(forPartnerA: true) == 10) // not 20
        let breakdown = c.breakdown(forPartnerA: true)
        #expect(breakdown.totalEarned == 10)                // not 20
        #expect(breakdown.entries.count == 1)               // rendered once
    }

    @Test func incomingUpsertUpdatesEveryDuplicateCopy() async throws {
        // upsertItem must refresh ALL same-id copies so whichever copy a display
        // surface picks is never stale.
        let (c, gw, ctx) = try make()
        let sharedID = UUID()
        for _ in 0..<2 {
            let row = RewardItem()
            row.id = sharedID; row.title = "Old title"; row.cost = 10
            ctx.insert(row)
        }
        try ctx.save()
        try await gw.saveItem(RewardItemEnvelope(
            id: sharedID, title: "New title", cost: 42, iconName: "gift.fill",
            isActive: true, sortOrder: 0, createdAt: Date()))

        await c.handleIncomingZoneChange()

        let rows = try ctx.fetch(FetchDescriptor<RewardItem>())
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0.title == "New title" && $0.cost == 42 })
    }
}
