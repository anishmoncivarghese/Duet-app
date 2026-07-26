// Duet/DuetTests/RulesSweepTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct RulesSweepTests {
    private func container() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: Rule.self, RuleVersion.self, Thread.self, configurations: config)
    }

    @Test func sweepDeletesRulesPastGrace() async throws {
        let c = try container()
        let gw = InMemoryRulesGateway()

        // Rule deleted 31 days ago — should be swept
        let expired = Rule(tag: .misc, createdByUserRecordName: "_alice")
        expired.deletedAt = Date(timeIntervalSinceNow: -31 * 86400)
        c.mainContext.insert(expired)
        try c.mainContext.save()

        await RulesSweeper.runSweep(context: c.mainContext, gateway: gw)

        let remaining = try c.mainContext.fetch(FetchDescriptor<Rule>())
        #expect(remaining.isEmpty)
        let deleted = await gw.deletedRuleIDs
        #expect(deleted.contains(expired.id))
    }

    @Test func sweepPreservesRulesWithinGrace() async throws {
        let c = try container()
        let gw = InMemoryRulesGateway()

        // Rule deleted 10 days ago — still within 30-day grace, should be kept
        let recent = Rule(tag: .chores, createdByUserRecordName: "_alice")
        recent.deletedAt = Date(timeIntervalSinceNow: -10 * 86400)
        c.mainContext.insert(recent)
        try c.mainContext.save()

        await RulesSweeper.runSweep(context: c.mainContext, gateway: gw)

        let remaining = try c.mainContext.fetch(FetchDescriptor<Rule>())
        #expect(remaining.count == 1)
        let deleted = await gw.deletedRuleIDs
        #expect(!deleted.contains(recent.id))
    }

    @Test func sweepIgnoresNonDeletedRules() async throws {
        let c = try container()
        let gw = InMemoryRulesGateway()

        let active = Rule(tag: .money, createdByUserRecordName: "_alice")
        // deletedAt is nil — active rule
        c.mainContext.insert(active)
        try c.mainContext.save()

        await RulesSweeper.runSweep(context: c.mainContext, gateway: gw)

        let remaining = try c.mainContext.fetch(FetchDescriptor<Rule>())
        #expect(remaining.count == 1)
    }

    @Test func sweepIsIdempotent() async throws {
        let c = try container()
        let gw = InMemoryRulesGateway()

        let expired = Rule(tag: .conflict, createdByUserRecordName: "_alice")
        expired.deletedAt = Date(timeIntervalSinceNow: -40 * 86400)
        c.mainContext.insert(expired)
        try c.mainContext.save()

        await RulesSweeper.runSweep(context: c.mainContext, gateway: gw)
        await RulesSweeper.runSweep(context: c.mainContext, gateway: gw)  // second run

        let remaining = try c.mainContext.fetch(FetchDescriptor<Rule>())
        #expect(remaining.isEmpty)
    }
}
