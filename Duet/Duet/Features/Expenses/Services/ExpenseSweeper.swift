// Duet/Duet/Features/Expenses/Services/ExpenseSweeper.swift
import Foundation
import SwiftData
import BackgroundTasks
import OSLog

enum ExpenseSweeper {

    static let taskIdentifier = "com.anishvarghese.Duet.expenseSweeper"
    private static let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "expenses")

    // MARK: - BGTask Registration

    static func register(container: ModelContainer) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else { return }
            refreshTask.expirationHandler = { refreshTask.setTaskCompleted(success: false) }
            Task { @MainActor in
                do {
                    let ctx = ModelContext(container)
                    try await runSweep(context: ctx)
                    refreshTask.setTaskCompleted(success: true)
                } catch {
                    logger.error("Sweep failed: \(error)")
                    refreshTask.setTaskCompleted(success: false)
                }
                scheduleNext()
            }
        }
    }

    static func scheduleNext() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 23 * 3600)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            logger.error("Failed to schedule sweep: \(error)")
        }
    }

    // MARK: - Sweep

    @MainActor
    static func runSweep(context: ModelContext) async throws {
        let yearMonth = currentYearMonth()
        let today = Date()
        let cal = Calendar.current

        var descriptor = FetchDescriptor<RecurringExpense>()
        descriptor.predicate = #Predicate { $0.isActive }
        let templates = try context.fetch(descriptor)

        for template in templates {
            // Skip if past endDate (endDate is last inclusive month)
            if let end = template.endDate {
                let endMonth = cal.dateComponents([.year, .month], from: end)
                let todayMonth = cal.dateComponents([.year, .month], from: today)
                let endYear = endMonth.year!
                let endMth = endMonth.month!
                let todayYear = todayMonth.year!
                let todayMth = todayMonth.month!
                guard (endYear > todayYear) || (endYear == todayYear && endMth >= todayMth) else {
                    continue
                }
            }

            let stableID = generatedID(templateID: template.id, yearMonth: yearMonth)

            // Dedup: fetch by stable ID — skips both already-generated AND wasManuallyDeleted sentinels
            var existing = FetchDescriptor<Expense>()
            existing.predicate = #Predicate { $0.id == stableID }
            existing.fetchLimit = 1
            guard try context.fetch(existing).isEmpty else { continue }

            // Compute target date: day clamped to last day of current month
            let comps = cal.dateComponents([.year, .month], from: today)
            let daysInMonth = cal.range(of: .day, in: .month, for: today)?.count ?? 30
            let day = min(template.dayOfMonth, daysInMonth)
            let targetDate = cal.date(from: DateComponents(
                year: comps.year, month: comps.month, day: day
            )) ?? today

            let expense = Expense()
            expense.id = stableID
            expense.title = template.title
            expense.amount = template.amount
            expense.date = targetDate
            expense.addedByUserID = template.addedByUserID
            expense.addedByName = template.addedByName
            expense.note = template.note
            expense.recurringSourceID = template.id
            expense.categoryID = template.categoryID
            context.insert(expense)
        }

        try context.save()
    }

    // MARK: - Helpers

    static func currentYearMonth() -> String {
        let comps = Calendar.current.dateComponents([.year, .month], from: Date())
        return String(format: "%04d-%02d", comps.year!, comps.month!)
    }

    /// Deterministic UUID derived from templateID + yearMonth.
    /// Both phones compute the same ID for the same template+month,
    /// so CloudKit last-write-wins deduplicates concurrent inserts to one record.
    static func generatedID(templateID: UUID, yearMonth: String) -> UUID {
        let seed = templateID.uuidString + "-" + yearMonth
        // FNV-1a 64-bit, two passes to fill 128 bits
        let lo = seed.utf8.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        let hi = seed.utf8.reversed().reduce(UInt64(0xcbf29ce484222325)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        let bytes: uuid_t = (
            UInt8(truncatingIfNeeded: lo >> 56),
            UInt8(truncatingIfNeeded: lo >> 48),
            UInt8(truncatingIfNeeded: lo >> 40),
            UInt8(truncatingIfNeeded: lo >> 32),
            UInt8(truncatingIfNeeded: lo >> 24),
            UInt8(truncatingIfNeeded: lo >> 16),
            UInt8(truncatingIfNeeded: lo >> 8),
            UInt8(truncatingIfNeeded: lo),
            UInt8(truncatingIfNeeded: hi >> 56),
            UInt8(truncatingIfNeeded: hi >> 48),
            UInt8(truncatingIfNeeded: hi >> 40),
            UInt8(truncatingIfNeeded: hi >> 32),
            UInt8(truncatingIfNeeded: hi >> 24),
            UInt8(truncatingIfNeeded: hi >> 16),
            UInt8(truncatingIfNeeded: hi >> 8),
            UInt8(truncatingIfNeeded: hi)
        )
        return UUID(uuid: bytes)
    }
}
