import Foundation
import SwiftData

/// Deletes ALL local shared data + pairing key material + the snapshot. Used by the
/// Settings "Start fresh / delete my data" action (this device only) and, in Plan C, by
/// the permanent-unpair clean-slate path. Local-only; CloudKit teardown is the caller's job.
enum SharedDataPurge {
    @MainActor
    static func purgeLocal(context: ModelContext, keychain: KeychainStoring = KeychainStore()) {
        let schema = context.container.schema
        // Delete each type only when it is registered in this container's schema.
        // Calling context.delete(model:) for an unregistered type raises an ObjC
        // NSException (not a catchable Swift error) and crashes the process.
        func purge<T: PersistentModel>(_ type: T.Type) {
            guard schema.entity(for: type) != nil else { return }
            try? context.delete(model: type)
        }
        purge(Message.self)
        purge(Reaction.self)
        purge(Memory.self)
        purge(Thread.self)
        purge(Rule.self)
        purge(RuleVersion.self)
        purge(Chore.self)
        purge(ChoreInstance.self)
        purge(PointsLedgerEntry.self)
        purge(NudgeEvent.self)
        purge(HouseholdBudget.self)
        purge(ExpenseCategory.self)
        purge(Expense.self)
        purge(RecurringExpense.self)
        purge(CalendarEvent.self)
        purge(ShoppingList.self)
        purge(ShoppingItem.self)
        purge(JournalEntry.self)
        purge(StepEntry.self)
        purge(CycleSettings.self)
        purge(CycleEvent.self)
        purge(Conflict.self)
        purge(RewardItem.self)
        purge(RewardRedemption.self)
        purge(Partnership.self)
        try? context.save()
        try? keychain.deleteAll()
        PartnershipSnapshot.clear()
    }
}
