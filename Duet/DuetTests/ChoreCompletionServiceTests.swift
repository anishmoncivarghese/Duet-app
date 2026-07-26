// Duet/DuetTests/ChoreCompletionServiceTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing
import UIKit

@MainActor
struct ChoreCompletionServiceTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: ChoreInstance.self, PointsLedgerEntry.self, NudgeEvent.self,
            configurations: config
        )
    }

    private func makeInstance(
        in context: ModelContext,
        difficulty: ChoreDifficulty = .medium,
        assignedToPartnerA: Bool = true
    ) throws -> ChoreInstance {
        let i = ChoreInstance()
        i.choreTitle = "Wash dishes"
        i.difficultyRaw = difficulty.rawValue
        i.assignedToPartnerA = assignedToPartnerA
        i.dueDate = Calendar.current.startOfDay(for: Date())
        context.insert(i)
        try context.save()
        return i
    }

    @Test func markCompleteSetsMediumPoints() throws {
        let container = try makeContainer()
        let instance = try makeInstance(in: container.mainContext, difficulty: .medium)
        let service = ChoreCompletionService(context: container.mainContext)

        try service.markComplete(instance, iAmPartnerA: true)

        #expect(instance.completedAt != nil)
        #expect(instance.completedByPartnerA == true)
        #expect(instance.pointsAwarded == 10) // medium = 10 pts
    }

    @Test func markCompleteForEasyChoreAwards5pts() throws {
        let container = try makeContainer()
        let instance = try makeInstance(in: container.mainContext, difficulty: .easy)
        let service = ChoreCompletionService(context: container.mainContext)

        try service.markComplete(instance, iAmPartnerA: true)

        #expect(instance.pointsAwarded == 5)
    }

    @Test func markCompleteForHardChoreAwards25pts() throws {
        let container = try makeContainer()
        // Assigned to partnerA, completed by partnerA — no bonus
        let instance = try makeInstance(in: container.mainContext, difficulty: .hard)
        let service = ChoreCompletionService(context: container.mainContext)

        try service.markComplete(instance, iAmPartnerA: true)

        #expect(instance.pointsAwarded == 25)
    }

    @Test func claimingPartnersTaskAwards1Point5xBonus() throws {
        let container = try makeContainer()
        // Assigned to partnerA, completed by partnerB = claimed
        let instance = try makeInstance(in: container.mainContext, difficulty: .medium, assignedToPartnerA: true)
        let service = ChoreCompletionService(context: container.mainContext)

        try service.markComplete(instance, iAmPartnerA: false) // partnerB claims partnerA's task

        #expect(instance.isClaimedByOther == true)
        #expect(instance.pointsAwarded == 15) // 10 * 1.5 = 15
    }

    @Test func markCompleteCreatesLedgerEntry() throws {
        let container = try makeContainer()
        let instance = try makeInstance(in: container.mainContext)
        let service = ChoreCompletionService(context: container.mainContext)

        try service.markComplete(instance, iAmPartnerA: true)

        let entries = try container.mainContext.fetch(FetchDescriptor<PointsLedgerEntry>())
        #expect(entries.count == 1)
        #expect(entries[0].earnedByPartnerA == true)
        #expect(entries[0].points == 10)
        #expect(entries[0].choreInstanceId == instance.id)
        #expect(entries[0].monthKey == PointsLedgerEntry.currentMonthKey())
    }

    @Test func markCompleteIsIdempotent() throws {
        let container = try makeContainer()
        let instance = try makeInstance(in: container.mainContext)
        let service = ChoreCompletionService(context: container.mainContext)

        try service.markComplete(instance, iAmPartnerA: true)
        try service.markComplete(instance, iAmPartnerA: true) // second call

        let entries = try container.mainContext.fetch(FetchDescriptor<PointsLedgerEntry>())
        #expect(entries.count == 1) // no duplicate entry
    }

    @Test func monthKeyIsInUTC() throws {
        let key = PointsLedgerEntry.currentMonthKey()
        // Format: "YYYY-MM"
        #expect(key.count == 7)
        #expect(key.contains("-"))
        let parts = key.split(separator: "-")
        #expect(parts.count == 2)
        #expect(Int(parts[0])! >= 2026)
        #expect(Int(parts[1])! >= 1)
        #expect(Int(parts[1])! <= 12)
    }

    @Test func markCompleteCreatesCompletionNudgeEvent() throws {
        let container = try makeContainer()
        let instance = try makeInstance(in: container.mainContext)
        let service = ChoreCompletionService(context: container.mainContext)

        try service.markComplete(instance, iAmPartnerA: true)

        let nudges = try container.mainContext.fetch(FetchDescriptor<NudgeEvent>())
        #expect(nudges.count == 1)
        #expect(nudges[0].isCompletion == true)
        #expect(nudges[0].sentByPartnerA == true)
        #expect(nudges[0].choreInstanceId == instance.id)
        #expect(nudges[0].consumed == false)
    }
}
