// Duet/Duet/DuetTests/Friction/ConflictModelTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct ConflictModelTests {
    @Test func defaultsAreCloudKitSafe() {
        let c = Conflict()
        #expect(c.title == "")
        #expect(c.topic == .other)
        #expect(c.severity == .fight)
        #expect(c.status == .open)
        #expect(c.trigger == nil)
        #expect(c.isResolved == false)
        #expect(c.hasPartnerPerspective == false)
    }

    @Test func enumsRoundTripThroughRawValues() {
        let c = Conflict()
        c.topicRaw = ConflictTopic.money.rawValue
        c.severityRaw = ConflictSeverity.serious.rawValue
        c.triggerRaw = ConflictTrigger.tired.rawValue
        c.statusRaw = ConflictStatus.resolved.rawValue
        #expect(c.topic == .money)
        #expect(c.severity == .serious)
        #expect(c.trigger == .tired)
        #expect(c.isResolved)
    }

    @Test func partnerPerspectiveDetected() {
        let c = Conflict()
        c.p2Text = "my side"
        #expect(c.hasPartnerPerspective)
    }

    @Test func insertsIntoContainer() throws {
        let ctx = ModelContext(sharedFrictionTestContainer)
        try ctx.delete(model: Conflict.self)
        let c = Conflict()
        c.title = "Dishes"
        ctx.insert(c)
        try ctx.save()
        let all = try ctx.fetch(FetchDescriptor<Conflict>())
        #expect(all.count == 1)
        #expect(all.first?.title == "Dishes")
    }
}
