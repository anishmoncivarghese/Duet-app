// Duet/DuetTests/ChoreSchedulerTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct ChoreSchedulerTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: Chore.self, ChoreInstance.self,
            configurations: config
        )
    }

    private func makeScheduler(container: ModelContainer) -> ChoreScheduler {
        ChoreScheduler(context: container.mainContext)
    }

    // UTC midnight of the local calendar date — matches how ChoreScheduler stores dueDate
    private func utcMidnight(of date: Date = Date()) -> Date {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return utcCal.date(from: comps)!
    }

    // Helper: make a chore with given cadence, saved to context
    private func insertChore(
        in context: ModelContext,
        cadence: ChoreCadence = .daily,
        assignedToPartnerA: Bool = true,
        altStartsWithPartnerA: Bool = true,
        altReferenceDate: Date = { var utcCal = Calendar(identifier: .gregorian); utcCal.timeZone = TimeZone(identifier: "UTC")!; let comps = Calendar.current.dateComponents([.year, .month, .day], from: Date()); return utcCal.date(from: comps)! }(),
        weekday: Int = Calendar.current.component(.weekday, from: Date()),
        monthDay: Int = Calendar.current.component(.day, from: Date())
    ) throws -> Chore {
        let c = Chore()
        c.title = "Test chore"
        c.cadenceRaw = cadence.rawValue
        c.assignedToPartnerA = assignedToPartnerA
        c.altStartsWithPartnerA = altStartsWithPartnerA
        c.altReferenceDate = altReferenceDate
        c.weekday = weekday
        c.monthDay = monthDay
        context.insert(c)
        try context.save()
        return c
    }

    @Test func dailyChoreGeneratesInstanceForToday() throws {
        let container = try makeContainer()
        let chore = try insertChore(in: container.mainContext, cadence: .daily)
        let scheduler = makeScheduler(container: container)

        try scheduler.run()

        let today = utcMidnight()
        let choreId = chore.id
        let all = try container.mainContext.fetch(FetchDescriptor<ChoreInstance>())
        let instances = all.filter { $0.choreId == choreId && $0.dueDate == today }
        #expect(instances.count == 1)
    }

    @Test func schedulerIsIdempotent() throws {
        let container = try makeContainer()
        try insertChore(in: container.mainContext, cadence: .daily)
        let scheduler = makeScheduler(container: container)

        try scheduler.run()
        try scheduler.run()

        let today = utcMidnight()
        let instances = try container.mainContext.fetch(
            FetchDescriptor<ChoreInstance>(predicate: #Predicate { $0.dueDate == today })
        )
        #expect(instances.count == 1) // no duplicates
    }

    @Test func weeklyChoreOnlyGeneratesOnMatchingWeekday() throws {
        let container = try makeContainer()
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let todayWeekday = cal.component(.weekday, from: today)
        // Use tomorrow's weekday so it does NOT generate today
        let otherWeekday = (todayWeekday % 7) + 1
        try insertChore(in: container.mainContext, cadence: .weekly, weekday: otherWeekday)
        let scheduler = makeScheduler(container: container)

        try scheduler.run()

        let instances = try container.mainContext.fetch(
            FetchDescriptor<ChoreInstance>(predicate: #Predicate { $0.dueDate == today })
        )
        #expect(instances.isEmpty) // wrong weekday, no instance today
    }

    @Test func alternatingDayChoreAssignsPartnerAOnEvenDays() throws {
        let container = try makeContainer()
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let today = utcMidnight()
        // Set reference = today, so daysSince = 0 (even), altStartsWithPartnerA = true → assigned to A
        try insertChore(
            in: container.mainContext,
            cadence: .alternatingDays,
            altStartsWithPartnerA: true,
            altReferenceDate: today
        )
        let scheduler = makeScheduler(container: container)

        try scheduler.run()

        let all = try container.mainContext.fetch(FetchDescriptor<ChoreInstance>())
        let instances = all.filter { $0.dueDate == today }
        #expect(instances.count == 1)
        #expect(instances[0].assignedToPartnerA == true)
    }

    @Test func alternatingDayChoreAssignsPartnerBOnOddDays() throws {
        let container = try makeContainer()
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let today = utcMidnight()
        // Reference = yesterday → daysSince = 1 (odd), altStartsWithPartnerA = true → assigned to B
        let yesterday = utcCal.date(byAdding: .day, value: -1, to: today)!
        try insertChore(
            in: container.mainContext,
            cadence: .alternatingDays,
            altStartsWithPartnerA: true,
            altReferenceDate: yesterday
        )
        let scheduler = makeScheduler(container: container)

        try scheduler.run()

        let all = try container.mainContext.fetch(FetchDescriptor<ChoreInstance>())
        let instances = all.filter { $0.dueDate == today }
        #expect(instances.count == 1)
        #expect(instances[0].assignedToPartnerA == false)
    }

    @Test func backfillClampsToChoreCreationDate() throws {
        let container = try makeContainer()
        let cal = Calendar.current
        // Chore created today — backfill should NOT generate instances for past days
        let chore = try insertChore(in: container.mainContext, cadence: .daily)
        let scheduler = makeScheduler(container: container)

        try scheduler.run()

        let twoDaysAgo = cal.date(byAdding: .day, value: -2, to: cal.startOfDay(for: Date()))!
        let choreId = chore.id
        let all = try container.mainContext.fetch(FetchDescriptor<ChoreInstance>())
        let instances = all.filter { $0.choreId == choreId && $0.dueDate == twoDaysAgo }
        // createdAt is today, so no backfill before today
        #expect(instances.isEmpty)
    }

    @Test func inactiveChoreIsSkipped() throws {
        let container = try makeContainer()
        let chore = try insertChore(in: container.mainContext, cadence: .daily)
        chore.isActive = false
        try container.mainContext.save()
        let scheduler = makeScheduler(container: container)

        try scheduler.run()

        let instances = try container.mainContext.fetch(FetchDescriptor<ChoreInstance>())
        #expect(instances.isEmpty)
    }
}
