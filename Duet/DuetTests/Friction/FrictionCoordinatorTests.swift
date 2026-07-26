// Duet/Duet/DuetTests/Friction/FrictionCoordinatorTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct FrictionCoordinatorTests {
    private func makeCoordinator(myUserID: String) throws -> (FrictionCoordinator, InMemoryFrictionGateway, ModelContext) {
        let ctx = ModelContext(sharedFrictionTestContainer)
        try ctx.delete(model: Conflict.self)
        let gw = InMemoryFrictionGateway()
        let c = FrictionCoordinator(modelContext: ctx, gateway: gw, myUserID: myUserID, partnerDisplayName: "Partner")
        return (c, gw, ctx)
    }

    @Test func createConflictPersistsAndSyncsSlot1() async throws {
        let (c, gw, _) = try makeCoordinator(myUserID: "me")
        let conflict = try await c.createConflict(
            title: "Dishes", topic: .chores, severity: .fight, trigger: .tired, myText: "you never help")
        #expect(conflict.p1AuthorID == "me")
        #expect(conflict.p1Text == "you never help")
        #expect(conflict.status == .open)
        let saved = await gw.conflicts[conflict.id]
        #expect(saved?.p1Text == "you never help")
    }

    @Test func addMyPerspectiveFillsPartnerSlot() async throws {
        let (c, gw, ctx) = try makeCoordinator(myUserID: "B")
        let conflict = Conflict()
        conflict.p1AuthorID = "A"; conflict.p1Text = "A side"; conflict.title = "X"
        ctx.insert(conflict); try ctx.save()
        try await c.addMyPerspective(text: "B side", mood: .okay, to: conflict)
        #expect(conflict.p2AuthorID == "B")
        #expect(conflict.p2Text == "B side")
        #expect(conflict.p2MoodRaw == ConflictMood.okay.rawValue)
        let saved = await gw.conflicts[conflict.id]
        #expect(saved?.p2Text == "B side")
    }

    @Test func eitherPartnerCanResolve() async throws {
        let (c, gw, ctx) = try makeCoordinator(myUserID: "B")
        let conflict = Conflict()
        conflict.p1AuthorID = "A"; conflict.title = "X"
        ctx.insert(conflict); try ctx.save()
        try await c.resolve(conflict, myMood: .closer)
        #expect(conflict.isResolved)
        #expect(conflict.resolvedByID == "B")
        #expect(conflict.resolvedAt != nil)
        #expect(await gw.lastResolvingFlag == true)
    }

    @Test func filterOpenVsResolved() async throws {
        let (c, _, ctx) = try makeCoordinator(myUserID: "me")
        let open = Conflict(); open.title = "open"; ctx.insert(open)
        let done = Conflict(); done.title = "done"; done.statusRaw = ConflictStatus.resolved.rawValue; ctx.insert(done)
        try ctx.save()
        #expect(try c.conflicts(resolved: false).count == 1)
        #expect(try c.conflicts(resolved: true).count == 1)
        #expect(try c.openCount() == 1)
    }

    @Test func incomingZoneChangeUpserts() async throws {
        let (c, gw, ctx) = try makeCoordinator(myUserID: "me")
        await gw.seed(ConflictEnvelope(
            id: UUID(), createdAt: Date(), occurredOn: Date(), title: "synced",
            topicRaw: ConflictTopic.money.rawValue, severityRaw: ConflictSeverity.fight.rawValue,
            triggerRaw: nil, statusRaw: ConflictStatus.open.rawValue, resolvedAt: nil, resolvedByID: nil,
            p1AuthorID: "A", p1Text: "a", p1MoodRaw: nil, p2AuthorID: nil, p2Text: nil, p2MoodRaw: nil))
        await c.handleIncomingZoneChange()
        let all = try ctx.fetch(FetchDescriptor<Conflict>())
        #expect(all.contains { $0.title == "synced" })
    }

    @Test func logGhostConflictsNeverDeletesAnything() async throws {
        let (c, gw, ctx) = try makeCoordinator(myUserID: "me")
        let ghost = Conflict()
        let real = Conflict()
        real.title = "Dishes standoff"
        ctx.insert(ghost); ctx.insert(real)
        try ctx.save()

        c.logGhostConflicts()

        #expect(try ctx.fetch(FetchDescriptor<Conflict>()).count == 2)
        #expect(await gw.deletedIDs.isEmpty)
    }

    @Test func ghostConflictsAreHiddenFromQueries() async throws {
        let (c, _, ctx) = try makeCoordinator(myUserID: "me")
        let ghost = Conflict()                          // blank title, default status = open
        let real = Conflict()
        real.title = "Dishes standoff"
        ctx.insert(ghost); ctx.insert(real)
        try ctx.save()

        #expect(try c.conflicts(resolved: false).count == 1)
        #expect(try c.allConflicts().count == 1)
    }
}
