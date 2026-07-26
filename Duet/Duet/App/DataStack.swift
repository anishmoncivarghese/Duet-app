import Foundation
import SwiftData

/// Owns the app's single `ModelContainer`. CloudKit automatic sync is
/// enabled in non-memory mode; tests pass `inMemory: true` to isolate.
enum DataStack {
    static let schema = Schema([
        Partnership.self,
        Thread.self,
        Message.self,
        Reaction.self,
        Memory.self,
        Rule.self,
        RuleVersion.self,
        Chore.self,
        ChoreInstance.self,
        PointsLedgerEntry.self,
        NudgeEvent.self,
        HouseholdBudget.self,
        ExpenseCategory.self,
        Expense.self,
        RecurringExpense.self,
        CalendarEvent.self,
        ShoppingList.self,
        ShoppingItem.self,
        JournalEntry.self,
        StepEntry.self,
        CycleSettings.self,
        CycleEvent.self,
        Conflict.self,
        RewardItem.self,
        RewardRedemption.self,
    ])

    static func makeContainer(inMemory: Bool = false, cloudKit: Bool = true) throws -> ModelContainer {
        let config = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: (inMemory || !cloudKit) ? .none : .automatic
        )
        return try ModelContainer(for: schema, configurations: [config])
    }

    /// Deletes the on-disk SwiftData SQLite store so a fresh one can be created.
    /// Called only when `makeContainer` fails (schema migration failure). CloudKit
    /// re-syncs all server-side data after the next successful launch.
    static func destroyLocalStore() {
        guard let appSupport = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
        for suffix in ["default.store", "default.store-shm", "default.store-wal"] {
            let url = appSupport.appending(path: suffix)
            try? FileManager.default.removeItem(at: url)
        }
    }
}
