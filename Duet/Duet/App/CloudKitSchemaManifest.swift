import Foundation

/// The single source of truth for every CUSTOM CloudKit record type the app writes.
/// Any new gateway record type MUST be added here (a test enforces it), and every type
/// here MUST be verified present in the PRODUCTION schema before release
/// (see docs/release-checklist.md). This exists because DuetCalendarEvent shipped in v1.1
/// without a Production deploy and silently broke all calendar sync (issues.md 2026-07-08).
enum CloudKitSchemaManifest {
    static let customRecordTypes: Set<String> = [
        "DuetCalendarEvent",      // Calendar events (off the CD_* mirror namespace)
        "CD_CalendarPing",        // Calendar push ping (Issue 1)
        "CD_Chore",
        "CD_ChoreInstance",
        "CD_Conflict",
        "CD_CycleEvent",
        "CD_CycleSettings",
        "CD_EncryptedAsset",
        "CD_Expense",
        "CD_HouseholdBudget",
        "CD_JournalEntry",
        "CD_LocationRequest",
        "CD_Memory",
        "CD_Message",
        "CD_MessagePing",         // Message push ping
        "CD_NudgeEvent",
        "CD_PartnerLocation",     // Find location + sharingEnabled
        "CD_PointsLedgerEntry",   // Rewards/chores points
        "CD_Reaction",
        "CD_RecurringExpense",
        "CD_RewardItem",          // Rewards catalog item (LiveRewardsGateway)
        "CD_RewardRedemption",    // Rewards redemption (LiveRewardsGateway)
        "CD_Rule",
        "CD_RuleVersion",
        "CD_ShoppingItem",
        "CD_ShoppingList",
        "CD_StepEntry",
        "CD_Thread",
    ]
}
