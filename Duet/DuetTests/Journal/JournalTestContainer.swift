// Shared ModelContainer for all Journal test suites.
// A single container registered once avoids the SwiftData two-container brk #1 crash
// (see CLAUDE.md → Known pitfalls). Both JournalEntryModelTests and
// JournalCoordinatorTests share this container; each test clears data before running.
@testable import Duet
import Foundation
import SwiftData

let sharedJournalTestContainer: ModelContainer = {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    do {
        // PointsLedgerEntry.self is intentionally excluded — ChoreCompletionServiceTests
        // registers it in the same process. Two containers with the same type causes brk #1.
        return try ModelContainer(for: JournalEntry.self, configurations: config)
    } catch {
        fatalError("Journal test ModelContainer failed: \(error)")
    }
}()
