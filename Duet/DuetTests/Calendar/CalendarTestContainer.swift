// Duet/DuetTests/Calendar/CalendarTestContainer.swift
@testable import Duet
import Foundation
import SwiftData

/// One container per process — creating a fresh ModelContainer per test crashes SwiftData
/// on this machine (EXC_BREAKPOINT/brk#1 family, see CLAUDE.md Known pitfalls). Tests take
/// a fresh ModelContext and wipe CalendarEvent rows for isolation (same pattern as
/// `sharedFrictionTestContainer`).
let sharedCalendarTestContainer: ModelContainer = {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    do {
        return try ModelContainer(for: CalendarEvent.self, configurations: config)
    } catch {
        fatalError("Calendar test ModelContainer failed: \(error)")
    }
}()
