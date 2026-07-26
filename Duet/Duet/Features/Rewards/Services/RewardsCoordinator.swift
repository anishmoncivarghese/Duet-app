// Duet/Duet/Duet/Features/Rewards/Services/RewardsCoordinator.swift
import CloudKit
import Foundation
import OSLog
import SwiftData

enum RewardsError: Error, Equatable { case insufficientPoints }

private extension Array where Element == PointsLedgerEntry {
    /// Collapse mirror-reset duplicate rows (same `id`) so totals count each entry once.
    /// Display-dedupe only — NEVER delete the duplicate rows (cardinal rule).
    func dedupedByID() -> [PointsLedgerEntry] {
        var seen = Set<UUID>()
        return filter { seen.insert($0.id).inserted }
    }
}

@MainActor
@Observable
final class RewardsCoordinator {
    private let modelContext: ModelContext
    private let gateway: RewardsGateway
    let iAmPartnerA: Bool
    let partnerDisplayName: String
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "rewards")
    private var changeTokenKey: String { "duet.rewards.changeToken.\(iAmPartnerA ? "A" : "B")" }

    private(set) var error: Error?

    init(modelContext: ModelContext, gateway: RewardsGateway, iAmPartnerA: Bool, partnerDisplayName: String) {
        self.modelContext = modelContext
        self.gateway = gateway
        self.iAmPartnerA = iAmPartnerA
        self.partnerDisplayName = partnerDisplayName
    }

    func ensureSubscription() async throws { try await gateway.ensureSubscription() }

    // MARK: - Wallet (earned − redeemed; NEVER writes the ledger)

    func wallet(forPartnerA p: Bool) -> Int {
        let earned = (try? modelContext.fetch(FetchDescriptor<PointsLedgerEntry>(
            predicate: #Predicate { $0.earnedByPartnerA == p && $0.points > 0 })))?
            .dedupedByID()
            .reduce(0) { $0 + $1.points } ?? 0
        // Pending + fulfilled redemptions HOLD/spend points; a declined one is refunded
        // (its cost no longer counts), so the redeemer's balance comes back.
        let spent = (try? modelContext.fetch(FetchDescriptor<RewardRedemption>(
            predicate: #Predicate { $0.redeemedByPartnerA == p && $0.statusRaw != "declined" })))?
            .reduce(0) { $0 + $1.cost } ?? 0
        return earned - spent
    }
    func myWallet() -> Int { wallet(forPartnerA: iAmPartnerA) }
    func partnerWallet() -> Int { wallet(forPartnerA: !iAmPartnerA) }

    func earnedThisMonth(forPartnerA p: Bool) -> Int {
        let key = PointsLedgerEntry.currentMonthKey()
        return (try? modelContext.fetch(FetchDescriptor<PointsLedgerEntry>(
            predicate: #Predicate { $0.earnedByPartnerA == p && $0.points > 0 && $0.monthKey == key })))?
            .dedupedByID()
            .reduce(0) { $0 + $1.points } ?? 0
    }

    /// Read-only audit projection: every `+` earning and `−` redemption for a
    /// partner, reverse-chronological, with totals. `net` equals
    /// `wallet(forPartnerA:)` by construction (same predicates). Does not mutate.
    func breakdown(forPartnerA p: Bool) -> WalletBreakdown {
        let earnings = ((try? modelContext.fetch(FetchDescriptor<PointsLedgerEntry>(
            predicate: #Predicate { $0.earnedByPartnerA == p && $0.points > 0 }))) ?? [])
            .dedupedByID()
        // Exclude declined (refunded) redemptions so the breakdown net matches the wallet.
        let redemptions = (try? modelContext.fetch(FetchDescriptor<RewardRedemption>(
            predicate: #Predicate { $0.redeemedByPartnerA == p && $0.statusRaw != "declined" }))) ?? []

        var entries: [WalletBreakdownEntry] = []
        var totalEarned = 0
        for e in earnings {
            totalEarned += e.points
            entries.append(WalletBreakdownEntry(
                id: e.id, kind: .earn, signedPoints: e.points,
                title: e.choreTitle.isEmpty ? "Points earned" : e.choreTitle,
                date: e.earnedAt, monthKey: e.monthKey,
                isBonus: e.isBonus, isSpecialRequest: false, status: nil, iconName: nil))
        }
        var totalRedeemed = 0
        for r in redemptions {
            totalRedeemed += r.cost
            let title = r.isSpecialRequest ? (r.customText ?? "Special Request") : r.itemTitle
            entries.append(WalletBreakdownEntry(
                id: r.id, kind: .redeem, signedPoints: -r.cost,
                title: title.isEmpty ? "Reward" : title,
                date: r.redeemedAt, monthKey: PointsLedgerEntry.monthKey(for: r.redeemedAt),
                isBonus: false, isSpecialRequest: r.isSpecialRequest, status: r.status, iconName: r.iconName))
        }
        // Reverse-chronological with a deterministic tiebreak (for stable tests).
        entries.sort { a, b in
            a.date != b.date ? a.date > b.date : a.id.uuidString > b.id.uuidString
        }
        return WalletBreakdown(entries: entries, totalEarned: totalEarned, totalRedeemed: totalRedeemed)
    }

    // MARK: - Menu

    func menu() throws -> [RewardItem] {
        var d = FetchDescriptor<RewardItem>(predicate: #Predicate { $0.isActive })
        d.sortBy = [SortDescriptor(\.sortOrder)]
        // Defensively drop any blank-title "ghost" items so a stray record can never
        // render as a nameless "0 pts" gift row even before cleanup runs. Also render
        // each logical id ONCE: mirroring resets duplicate rows under the same id
        // (SwiftData can't enforce uniqueness with CloudKit attached), and duplicate
        // rows must be display-deduped, NEVER deleted — locally deleting a duplicate
        // was proven to cloud-delete the real record for both partners (issues.md
        // 2026-07-05 dev-run incident). upsertItem keeps every copy's fields in sync,
        // so which copy renders doesn't matter.
        var seen = Set<UUID>()
        return try modelContext.fetch(d)
            .filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .filter { seen.insert($0.id).inserted }
    }

    func seedIfNeeded() throws {
        let existing = try modelContext.fetch(FetchDescriptor<RewardItem>())
        guard existing.isEmpty else { return }
        for p in RewardsSeed.presets {
            let item = RewardItem()
            item.id = p.id; item.title = p.title; item.cost = p.cost
            item.iconName = p.icon; item.sortOrder = p.order
            modelContext.insert(item)
        }
        try modelContext.save()
        Task {
            for p in RewardsSeed.presets {
                try? await gateway.saveItem(RewardItemEnvelope(
                    id: p.id, title: p.title, cost: p.cost, iconName: p.icon,
                    isActive: true, sortOrder: p.order, createdAt: Date()))
            }
        }
    }

    /// One-time bump of the default reward costs (the originals — 15–30 pts — were too low).
    /// Only updates preset items that STILL hold their original default cost, so any price the
    /// user changed via Edit is preserved. Idempotent across devices (matched by preset UUID).
    func migrateDefaultCostsIfNeeded() async {
        let key = "duet.rewards.defaultCostBump.v2"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let newCostByID = Dictionary(uniqueKeysWithValues: RewardsSeed.presets.map { ($0.id, $0.cost) })
        let items = (try? modelContext.fetch(FetchDescriptor<RewardItem>())) ?? []
        var changed = false
        for item in items {
            guard let oldCost = RewardsSeed.originalCostByID[item.id],
                  item.cost == oldCost,
                  let newCost = newCostByID[item.id], newCost != oldCost else { continue }
            item.cost = newCost
            try? await gateway.saveItem(envelope(item))
            changed = true
        }
        if changed { try? modelContext.save() }
        UserDefaults.standard.set(true, forKey: key)
    }

    func addItem(title: String, cost: Int, iconName: String) async throws {
        let item = RewardItem()
        item.title = title; item.cost = cost; item.iconName = iconName
        item.sortOrder = (try? menu().count) ?? 0
        modelContext.insert(item)
        try modelContext.save()
        try await gateway.saveItem(envelope(item))
    }

    func updateItem(_ item: RewardItem, title: String, cost: Int, iconName: String) async throws {
        item.title = title; item.cost = cost; item.iconName = iconName
        try modelContext.save()
        try await gateway.saveItem(envelope(item))
    }

    func removeItem(_ item: RewardItem) async throws {
        item.isActive = false
        try modelContext.save()
        try await gateway.saveItem(envelope(item))
    }

    // MARK: - Redeem

    @discardableResult
    func redeem(itemTitle: String, iconName: String, cost: Int) async throws -> RewardRedemption {
        guard myWallet() >= cost else { throw RewardsError.insufficientPoints }
        let r = RewardRedemption()
        r.itemTitle = itemTitle; r.iconName = iconName; r.cost = cost
        r.redeemedByPartnerA = iAmPartnerA
        modelContext.insert(r)
        try modelContext.save()
        try await gateway.saveRedemption(envelope(r), fulfilling: false)
        return r
    }

    @discardableResult
    func sendSpecialRequest(text: String) async throws -> RewardRedemption {
        let cost = RewardsSeed.specialRequestCost
        guard myWallet() >= cost else { throw RewardsError.insufficientPoints }
        let r = RewardRedemption()
        r.itemTitle = "Special Request"; r.iconName = "sparkles"; r.cost = cost
        r.isSpecialRequest = true; r.customText = text
        r.redeemedByPartnerA = iAmPartnerA
        modelContext.insert(r)
        try modelContext.save()
        try await gateway.saveRedemption(envelope(r), fulfilling: false)
        return r
    }

    /// Partner APPROVES the request — the held points become a permanent spend.
    func fulfill(_ r: RewardRedemption) async throws {
        r.statusRaw = RedemptionStatus.fulfilled.rawValue
        r.fulfilledAt = Date()
        try modelContext.save()
        try await gateway.saveRedemption(envelope(r), fulfilling: true)
    }

    /// Partner DECLINES the request — the held points are refunded (the redemption's cost
    /// stops counting against the redeemer's wallet on both devices once this syncs).
    func decline(_ r: RewardRedemption) async throws {
        r.statusRaw = RedemptionStatus.declined.rawValue
        try modelContext.save()
        try await gateway.saveRedemption(envelope(r), fulfilling: true)
    }

    // MARK: - Queries

    func requestsToFulfill() throws -> [RewardRedemption] {
        let mine = iAmPartnerA
        return try modelContext.fetch(FetchDescriptor<RewardRedemption>(
            predicate: #Predicate { $0.redeemedByPartnerA != mine && $0.statusRaw == "pending" }))
    }
    func requestsWaitingOnPartner() throws -> [RewardRedemption] {
        let mine = iAmPartnerA
        return try modelContext.fetch(FetchDescriptor<RewardRedemption>(
            predicate: #Predicate { $0.redeemedByPartnerA == mine && $0.statusRaw == "pending" }))
    }
    func history() throws -> [RewardRedemption] {
        var d = FetchDescriptor<RewardRedemption>(predicate: #Predicate { $0.statusRaw == "fulfilled" })
        d.sortBy = [SortDescriptor(\.fulfilledAt, order: .reverse)]
        return try modelContext.fetch(d)
    }

    // MARK: - Sync

    func handleIncomingZoneChange() async {
        let tokenData = UserDefaults.standard.data(forKey: changeTokenKey)
        do {
            let result = try await gateway.fetchChanges(since: tokenData)
            for env in result.items { try upsertItem(env) }
            for env in result.redemptions {
                let before = redemptionSnapshot(id: env.id)
                try upsertRedemption(env)
                RewardsNotificationService.handle(
                    env: env, previouslyExisted: before.existed, previouslyFulfilled: before.fulfilled,
                    iAmPartnerA: iAmPartnerA, partnerName: partnerDisplayName)
            }
            for id in result.deletedItemIDs { deleteLocalItem(id) }
            // Apply redemption deletions too, so a server-side removal can't leave a
            // stale row that keeps subtracting its cost from the wallet forever.
            for id in result.deletedRedemptionIDs { deleteLocalRedemption(id) }
            if let t = result.newToken { UserDefaults.standard.set(t, forKey: changeTokenKey) }
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            UserDefaults.standard.removeObject(forKey: changeTokenKey)
            await handleIncomingZoneChange()
        } catch {
            self.error = error
            logger.error("rewards sync failed: \(error, privacy: .public)")
        }
    }

    // MARK: - Private

    private struct RSnap { let existed: Bool; let fulfilled: Bool }
    private func redemptionSnapshot(id: UUID) -> RSnap {
        guard let r = try? modelContext.fetch(FetchDescriptor<RewardRedemption>(predicate: #Predicate { $0.id == id })).first
        else { return RSnap(existed: false, fulfilled: false) }
        return RSnap(existed: true, fulfilled: r.isFulfilled)
    }

    private func upsertItem(_ env: RewardItemEnvelope) throws {
        // Never import a "ghost" reward — a real menu item always has a title (the editor
        // disables Add/Save on a blank one). A blank-title record in the shared zone is a
        // stray/early-dev artifact; importing it would render a "0 pts" gift row with no
        // name. Drop it here so it can never be stored locally.
        guard !env.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let id = env.id
        // Mirroring resets can leave several rows sharing one id (never deleted — see
        // menu()). Apply the incoming fields to ALL of them so whichever copy a display
        // surface picks is never stale.
        let existing = try modelContext.fetch(FetchDescriptor<RewardItem>(predicate: #Predicate { $0.id == id }))
        let rows: [RewardItem]
        if existing.isEmpty {
            let i = RewardItem()
            i.id = env.id
            modelContext.insert(i)
            rows = [i]
        } else {
            rows = existing
        }
        for i in rows {
            i.title = env.title; i.cost = env.cost; i.iconName = env.iconName
            i.isActive = env.isActive; i.sortOrder = env.sortOrder; i.createdAt = env.createdAt
        }
        try modelContext.save()
    }

    /// Detects blank-title "ghost" reward items and logs them WITHOUT deleting. The CloudKit
    /// mirror imports gateway records as ghost rows and links the pair; deleting the local
    /// ghost can delete the REAL record from CloudKit for both partners (issues.md
    /// 2026-07-03). Ghosts stay hidden by the blank-title filter in `menu()`.
    func logGhostRewardItems() {
        let all = (try? modelContext.fetch(FetchDescriptor<RewardItem>())) ?? []
        let ghosts = all.filter { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !ghosts.isEmpty else { return }
        logger.info("🎁RWD ghosts present (hidden, NOT deleted): \(ghosts.count)")
    }

    /// One line per menu row — enough to see duplicate ids / ghosts in Console when the
    /// menu misbehaves on a real device.
    func logMenuDiagnostics() {
        let all = (try? modelContext.fetch(FetchDescriptor<RewardItem>())) ?? []
        let rows = all
            .sorted { $0.sortOrder < $1.sortOrder }
            .map { "\($0.id.uuidString.prefix(8)) '\($0.title)' \($0.cost)pts active=\($0.isActive) sort=\($0.sortOrder)" }
            .joined(separator: " | ")
        logger.info("🎁RWD menu rows (\(all.count)): \(rows, privacy: .public)")
    }

    private func upsertRedemption(_ env: RewardRedemptionEnvelope) throws {
        let id = env.id
        let existing = try modelContext.fetch(FetchDescriptor<RewardRedemption>(predicate: #Predicate { $0.id == id })).first
        let r = existing ?? RewardRedemption()
        if existing == nil { r.id = env.id; modelContext.insert(r) }
        r.itemTitle = env.itemTitle; r.iconName = env.iconName; r.cost = env.cost
        r.isSpecialRequest = env.isSpecialRequest; r.customText = env.customText
        r.redeemedByPartnerA = env.redeemedByPartnerA; r.statusRaw = env.statusRaw
        r.redeemedAt = env.redeemedAt; r.fulfilledAt = env.fulfilledAt
        try modelContext.save()
    }

    private func deleteLocalItem(_ id: UUID) {
        // Tombstone-driven (the record is already gone from the zone) — remove EVERY
        // local copy of the id, else a mirror-reset duplicate survives forever.
        let rows = (try? modelContext.fetch(FetchDescriptor<RewardItem>(predicate: #Predicate { $0.id == id }))) ?? []
        guard !rows.isEmpty else { return }
        for i in rows { modelContext.delete(i) }
        try? modelContext.save()
    }

    private func deleteLocalRedemption(_ id: UUID) {
        if let r = try? modelContext.fetch(FetchDescriptor<RewardRedemption>(predicate: #Predicate { $0.id == id })).first {
            modelContext.delete(r); try? modelContext.save()
        }
    }

    private func envelope(_ i: RewardItem) -> RewardItemEnvelope {
        RewardItemEnvelope(id: i.id, title: i.title, cost: i.cost, iconName: i.iconName,
                           isActive: i.isActive, sortOrder: i.sortOrder, createdAt: i.createdAt)
    }
    private func envelope(_ r: RewardRedemption) -> RewardRedemptionEnvelope {
        RewardRedemptionEnvelope(id: r.id, itemTitle: r.itemTitle, iconName: r.iconName, cost: r.cost,
                                 isSpecialRequest: r.isSpecialRequest, customText: r.customText,
                                 redeemedByPartnerA: r.redeemedByPartnerA, statusRaw: r.statusRaw,
                                 redeemedAt: r.redeemedAt, fulfilledAt: r.fulfilledAt)
    }

    // MARK: - Solo backfill

    /// One-time solo→paired backfill: pushes the reward menu (including soft-deleted
    /// items so isActive=false propagates) and redemption history. Idempotent.
    func soloBackfill() async -> Bool {
        var ok = true
        for item in (try? modelContext.fetch(FetchDescriptor<RewardItem>())) ?? [] {
            do { try await gateway.saveItem(envelope(item)) } catch { ok = false }
        }
        for redemption in (try? modelContext.fetch(FetchDescriptor<RewardRedemption>())) ?? [] {
            do { try await gateway.saveRedemption(envelope(redemption), fulfilling: false) } catch { ok = false }
        }
        return ok
    }
}
