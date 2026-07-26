// Shared ModelContainer for all PeriodTracker test suites.
// A single container registered once avoids the SwiftData two-container brk #1 crash.
// CycleEvent + CycleSettings are new types not used by any other test suite.
@testable import Duet
import Foundation
import SwiftData

let sharedCycleTestContainer: ModelContainer = {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    do {
        return try ModelContainer(for: CycleEvent.self, CycleSettings.self, configurations: config)
    } catch {
        fatalError("Cycle test ModelContainer failed: \(error)")
    }
}()
