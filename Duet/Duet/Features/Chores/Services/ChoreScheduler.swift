// Duet/Duet/Features/Chores/Services/ChoreScheduler.swift
import Foundation
import SwiftData

@MainActor
final class ChoreScheduler {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func run() throws {
        let chores = try context.fetch(
            FetchDescriptor<Chore>(predicate: #Predicate { $0.isActive })
        )

        // Deactivate ghost chores (empty title — synced back from old CloudKit records).
        // These generate instances that are invisible in Plan view but count in the badge.
        for chore in chores where chore.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            chore.isActive = false
        }

        // Re-derive the active set after deactivating ghost chores.
        let activeChoreIDs = Set(chores.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.map(\.id))
        let allChoreIDs = Set(
            try context.fetch(FetchDescriptor<Chore>()).map(\.id)
        )
        let allInstances = try context.fetch(FetchDescriptor<ChoreInstance>())
        for instance in allInstances where instance.completedAt == nil {
            let emptyTitle   = instance.choreTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let parentDeleted  = !allChoreIDs.contains(instance.choreId)
            let parentInactive = !activeChoreIDs.contains(instance.choreId)
            if emptyTitle || parentDeleted || parentInactive { context.delete(instance) }
        }

        let localCal = Calendar.current
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let today = localCal.startOfDay(for: Date())
        let backfillStart = localCal.date(byAdding: .day, value: -3, to: today)!
        let forwardEnd = localCal.date(byAdding: .day, value: 6, to: today)!

        for chore in chores where !chore.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let choreStart = localCal.startOfDay(for: chore.createdAt)
            // Clamp backfill to chore creation date
            let windowStart = laterDate(backfillStart, choreStart)
            var cursor = windowStart
            while cursor <= forwardEnd {
                if shouldGenerate(chore: chore, for: cursor, localCal: localCal) {
                    try generateIfNeeded(chore: chore, dueDate: cursor, localCal: localCal, utcCal: utcCal)
                }
                guard let next = localCal.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
        }
        try context.save()
    }

    private func shouldGenerate(
        chore: Chore, for date: Date,
        localCal: Calendar
    ) -> Bool {
        switch chore.cadence {
        case .daily:
            return true
        case .alternatingDays:
            return true // always generate; assignment is set in generateIfNeeded
        case .weekly:
            return localCal.component(.weekday, from: date) == chore.weekday
        case .monthly:
            let lastDay = localCal.range(of: .day, in: .month, for: date)!.count
            let targetDay = min(chore.monthDay, lastDay)
            return localCal.component(.day, from: date) == targetDay
        }
    }

    private func assignedToPartnerA(chore: Chore, for date: Date, utcCal: Calendar) -> Bool {
        switch chore.cadence {
        case .alternatingDays:
            // Both altReferenceDate and date are already UTC midnight (stored that way at creation)
            let ref = chore.altReferenceDate
            let target = date
            let days = utcCal.dateComponents([.day], from: ref, to: target).day ?? 0
            let isEven = abs(days) % 2 == 0
            return isEven == chore.altStartsWithPartnerA
        default:
            return chore.assignedToPartnerA
        }
    }

    private func generateIfNeeded(chore: Chore, dueDate: Date, localCal: Calendar, utcCal: Calendar) throws {
        // Store dueDate as UTC midnight of the local calendar date (e.g. IST "May 25" → 2026-05-25 00:00 UTC)
        let localComps = localCal.dateComponents([.year, .month, .day], from: dueDate)
        guard let utcDueDate = utcCal.date(from: localComps) else { return }

        let choreId = chore.id
        let existing = try context.fetch(FetchDescriptor<ChoreInstance>(
            predicate: #Predicate { $0.dueDate == utcDueDate }
        ))
        // Post-filter by choreId (compound UUID predicates are unsupported in SwiftData)
        guard existing.filter({ $0.choreId == choreId }).isEmpty else { return }

        let instance = ChoreInstance()
        instance.choreId = chore.id
        instance.choreTitle = chore.title
        instance.difficultyRaw = chore.difficultyRaw
        instance.timeOfDayRaw = chore.timeOfDayRaw   // denormalize for grouping without extra fetch
        instance.dueDate = utcDueDate
        instance.assignedToPartnerA = assignedToPartnerA(chore: chore, for: utcDueDate, utcCal: utcCal)
        context.insert(instance)
    }
}

private func laterDate(_ a: Date, _ b: Date) -> Date { a > b ? a : b }
