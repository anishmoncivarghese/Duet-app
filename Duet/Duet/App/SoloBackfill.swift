// Duet/Duet/App/SoloBackfill.swift
// One-time solo→paired migration. When an install that ran in solo mode completes
// pairing, every solo-created local row must reach the couple's shared zone (and
// journal/cycle rows must be re-encrypted from the solo key to the shared key)
// or the partner will never see pre-pairing data.
//
// Runs from buildSecondaryCoordinatorsIfNeeded once the Live coordinators exist.
// Idempotent: every push is a CloudKit upsert, so a partial failure simply retries
// in full on the next launch. The done-flag is only set when every feature
// succeeded; the solo Keychain keys are deleted only after journal + cycle were
// actually migrated.
import Foundation
import SwiftData

@MainActor
enum SoloBackfill {
    static let doneKey = "duet.solo.backfillDone.v1"
    private static var isRunning = false

    /// True when this install ever ran solo and the post-pairing backfill hasn't
    /// completed yet.
    static var isNeeded: Bool {
        UserDefaults.standard.bool(forKey: SoloCrypto.everSoloKey) &&
        !UserDefaults.standard.bool(forKey: doneKey)
    }

    /// Solo users are always "Partner A" locally. If this device later ACCEPTS a pairing
    /// invite it becomes Partner B — so every solo-era A-flag (chore assignment, points
    /// attribution, redemptions, nudges) must flip once, or the user's solo history would
    /// be credited to their partner. Runs SYNCHRONOUSLY from buildSecondaryCoordinatorsIfNeeded
    /// before any zone fetch can import partner rows (which must never be flipped).
    static func flipSoloRolesIfNeeded(context: ModelContext) {
        let flipKey = "duet.solo.roleFlipDone.v1"
        guard isNeeded, !UserDefaults.standard.bool(forKey: flipKey) else { return }
        guard let p = try? context.fetch(FetchDescriptor<Partnership>()).first,
              p.pairingStatus == .active else { return }
        defer { UserDefaults.standard.set(true, forKey: flipKey) }
        guard !p.iAmPartnerA else { return }   // inviter stays Partner A — flags already correct
        for chore in (try? context.fetch(FetchDescriptor<Chore>())) ?? [] {
            chore.assignedToPartnerA.toggle()
            chore.altStartsWithPartnerA.toggle()
        }
        for instance in (try? context.fetch(FetchDescriptor<ChoreInstance>())) ?? [] {
            instance.assignedToPartnerA.toggle()
            if let done = instance.completedByPartnerA { instance.completedByPartnerA = !done }
        }
        for entry in (try? context.fetch(FetchDescriptor<PointsLedgerEntry>())) ?? [] {
            entry.earnedByPartnerA.toggle()
        }
        for redemption in (try? context.fetch(FetchDescriptor<RewardRedemption>())) ?? [] {
            redemption.redeemedByPartnerA.toggle()
        }
        for nudge in (try? context.fetch(FetchDescriptor<NudgeEvent>())) ?? [] {
            nudge.sentByPartnerA.toggle()
        }
        try? context.save()
    }

    // swiftlint:disable:next function_parameter_count
    static func run(
        journal: JournalCoordinator?,
        cycle: CycleCoordinator?,
        chores: ChoresCoordinator?,
        calendar: CalendarCoordinator?,
        shopping: ShoppingCoordinator?,
        expenses: ExpensesCoordinator?,
        rewards: RewardsCoordinator?,
        steps: StepCoordinator?,
        rules: RulesCoordinator? = nil,
        friction: FrictionCoordinator? = nil
    ) async {
        guard isNeeded, !isRunning else { return }
        isRunning = true
        defer { isRunning = false }

        // partnershipID is only used as a Keychain-label hint, which the solo store ignores.
        let soloSession = SoloCrypto.existingSoloSession(partnershipID: UUID())

        var allOK = true
        if let journal { allOK = await journal.soloBackfill(soloSession: soloSession) && allOK }
        if let cycle { allOK = await cycle.soloBackfill(soloSession: soloSession) && allOK }
        if let chores { allOK = await chores.soloBackfill() && allOK }
        if let calendar { allOK = await calendar.soloBackfill() && allOK }
        if let shopping { allOK = await shopping.soloBackfill() && allOK }
        if let expenses { allOK = await expenses.soloBackfill() && allOK }
        if let rewards { allOK = await rewards.soloBackfill() && allOK }
        if let steps { allOK = await steps.soloBackfill() && allOK }
        if let rules { allOK = await rules.soloBackfill(soloSession: soloSession) && allOK }
        if let friction { allOK = await friction.soloBackfill() && allOK }

        if allOK, journal != nil, cycle != nil, rules != nil {
            UserDefaults.standard.set(true, forKey: doneKey)
            // Journal/cycle rows are re-encrypted with the couple's key — the solo
            // key material is no longer referenced by anything.
            try? SoloKeychainStore().deleteAll()
        }
    }
}
