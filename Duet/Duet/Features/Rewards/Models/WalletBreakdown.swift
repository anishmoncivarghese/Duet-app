// Duet/Duet/Duet/Features/Rewards/Models/WalletBreakdown.swift
import Foundation

/// Whether a breakdown row added points (earn) or spent them (redeem).
enum WalletEntryKind: Sendable { case earn, redeem }

/// One row of a partner's points audit timeline. Value type — not persisted;
/// projected from `PointsLedgerEntry` (earn) and `RewardRedemption` (redeem) so
/// the wallet (earned − redeemed) is fully auditable.
struct WalletBreakdownEntry: Identifiable, Sendable {
    let id: UUID
    let kind: WalletEntryKind
    let signedPoints: Int        // +points (earn) or -cost (redeem)
    let title: String
    let date: Date
    let monthKey: String         // "YYYY-MM" UTC, for grouping
    let isBonus: Bool            // earn only
    let isSpecialRequest: Bool   // redeem only
    let status: RedemptionStatus?// redeem only (nil for earn)
    let iconName: String?        // redeem icon (earn uses a fixed glyph)
}

/// A partner's complete points breakdown. `net` equals
/// `RewardsCoordinator.wallet(forPartnerA:)` by construction.
struct WalletBreakdown: Sendable {
    let entries: [WalletBreakdownEntry]   // reverse-chronological
    let totalEarned: Int
    let totalRedeemed: Int
    var net: Int { totalEarned - totalRedeemed }
}
