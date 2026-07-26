// Duet/DuetTests/ChoreNudgeServiceTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct ChoreNudgeServiceTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: ChoreInstance.self, NudgeEvent.self,
            configurations: config
        )
    }

    private func makeInstance(in context: ModelContext) throws -> ChoreInstance {
        let i = ChoreInstance()
        i.choreTitle = "Take out garbage"
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        i.dueDate = utcCal.date(from: comps)!  // UTC midnight of local today
        i.assignedToPartnerA = false
        context.insert(i)
        try context.save()
        return i
    }

    @Test func nudgeCreatesNudgeEvent() throws {
        let container = try makeContainer()
        let instance = try makeInstance(in: container.mainContext)
        let service = ChoreNudgeService(context: container.mainContext)

        try service.sendNudge(for: instance, iAmPartnerA: true)

        let events = try container.mainContext.fetch(FetchDescriptor<NudgeEvent>())
        #expect(events.count == 1)
        #expect(events[0].choreInstanceId == instance.id)
        #expect(events[0].sentByPartnerA == true)
        #expect(events[0].consumed == false)
    }

    @Test func nudgeSetsLastNudgedAt() throws {
        let container = try makeContainer()
        let instance = try makeInstance(in: container.mainContext)
        let service = ChoreNudgeService(context: container.mainContext)

        try service.sendNudge(for: instance, iAmPartnerA: true)

        #expect(instance.lastNudgedAt != nil)
    }

    @Test func secondNudgeSameDayIsBlocked() throws {
        let container = try makeContainer()
        let instance = try makeInstance(in: container.mainContext)
        let service = ChoreNudgeService(context: container.mainContext)

        try service.sendNudge(for: instance, iAmPartnerA: true)
        try service.sendNudge(for: instance, iAmPartnerA: true)

        let events = try container.mainContext.fetch(FetchDescriptor<NudgeEvent>())
        #expect(events.count == 1)
    }

    @Test func consumePendingNudgesMarksConsumedAndIgnoresCompletionEvents() throws {
        let container = try makeContainer()
        let context = container.mainContext
        // Nudge reminder from partner (sentByPartnerA = false, isCompletion = false)
        let nudge = NudgeEvent()
        nudge.choreInstanceId = UUID()
        nudge.choreTitle = "Take out garbage"
        nudge.sentByPartnerA = false
        nudge.consumed = false
        nudge.isCompletion = false
        context.insert(nudge)
        // Completion event — should NOT be consumed by consumePendingNudges
        let completion = NudgeEvent()
        completion.choreInstanceId = UUID()
        completion.choreTitle = "Wash dishes"
        completion.sentByPartnerA = false
        completion.consumed = false
        completion.isCompletion = true
        context.insert(completion)
        try context.save()

        let service = ChoreNudgeService(context: context)
        try service.consumePendingNudges(iAmPartnerA: true) // local user is partnerA

        let events = try context.fetch(FetchDescriptor<NudgeEvent>())
        let nudgeEvent = events.first { !$0.isCompletion }!
        let completionEvent = events.first { $0.isCompletion }!
        #expect(nudgeEvent.consumed == true)
        #expect(completionEvent.consumed == false) // untouched by consumePendingNudges
    }
}
