// Shared ModelContainer for all Health/Step test suites.
// A single container registered once avoids the SwiftData two-container brk #1 crash.
// PointsLedgerEntry.self is included here so checkAndAwardPoints() tests can run its
// insert path. The Step test suite is always verified in isolation via -only-testing
// so ChoreCompletionServiceTests (which also registers PointsLedgerEntry) never
// co-loads in the same run. If a future full-suite run traps with brk #1, remove
// PointsLedgerEntry.self and downgrade the award tests to flag-only assertions.
@testable import Duet
import Foundation
import SwiftData

let sharedStepTestContainer: ModelContainer = {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    do {
        return try ModelContainer(for: StepEntry.self, PointsLedgerEntry.self, configurations: config)
    } catch {
        fatalError("Step test ModelContainer failed: \(error)")
    }
}()
