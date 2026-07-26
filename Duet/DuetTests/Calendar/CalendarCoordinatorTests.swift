@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct CalendarCoordinatorTests {

    private func makeCoordinator() throws -> (CalendarCoordinator, ModelContext, InMemoryCalendarGateway) {
        // Shared container + fresh context per test: creating a ModelContainer per test
        // crashes SwiftData on this machine (brk#1 pitfall — same pattern as Friction).
        let ctx = ModelContext(sharedCalendarTestContainer)
        try ctx.delete(model: CalendarEvent.self)
        try ctx.save()
        let gateway = InMemoryCalendarGateway()
        let coord = CalendarCoordinator(modelContext: ctx, gateway: gateway)
        return (coord, ctx, gateway)
    }

    private func makeEnvelope(id: UUID = UUID(), title: String = "Test") -> CalendarEventEnvelope {
        CalendarEventEnvelope(
            id: id, title: title,
            startDate: Date(), endDate: Date().addingTimeInterval(3600),
            isAllDay: false, repeatsYearly: false,
            location: "", note: "",
            addedByUserID: "_alice", addedByName: "Alice",
            reminderMinutesBefore: -1, createdAt: Date()
        )
    }

    @Test func saveNewEventInsertsIntoSwiftData() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let event = CalendarEvent()
        event.title = "Dinner"
        event.addedByUserID = "_alice"
        event.addedByName = "Alice"
        try await coord.saveEvent(event)
        let stored = try ctx.fetch(FetchDescriptor<CalendarEvent>())
        #expect(stored.count == 1)
        #expect(stored.first?.title == "Dinner")
    }

    @Test func saveNewEventCallsGateway() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        let event = CalendarEvent()
        event.id = UUID()
        event.title = "Lunch"
        event.addedByUserID = "_alice"
        event.addedByName = "Alice"
        try await coord.saveEvent(event)
        let saved = await gateway.events
        #expect(saved[event.id] != nil)
        #expect(saved[event.id]?.title == "Lunch")
    }

    @Test func saveExistingEventUpdatesGateway() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let event = CalendarEvent()
        event.title = "Old title"
        event.addedByUserID = "_alice"
        event.addedByName = "Alice"
        ctx.insert(event)
        try ctx.save()
        event.title = "New title"
        try await coord.saveEvent(event)
        let saved = await gateway.events
        #expect(saved[event.id]?.title == "New title")
    }

    @Test func deleteEventRemovesFromSwiftData() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let event = CalendarEvent()
        event.addedByUserID = "_alice"
        event.addedByName = "Alice"
        ctx.insert(event)
        try ctx.save()
        try await coord.deleteEvent(event)
        let stored = try ctx.fetch(FetchDescriptor<CalendarEvent>())
        #expect(stored.isEmpty)
    }

    @Test func deleteEventCallsGateway() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let event = CalendarEvent()
        event.addedByUserID = "_alice"
        event.addedByName = "Alice"
        ctx.insert(event)
        try ctx.save()
        let deletedID = event.id
        try await coord.deleteEvent(event)
        let deletedIDs = await gateway.deletedIDs
        #expect(deletedIDs.contains(deletedID))
    }

    @Test func handleIncomingZoneChangeUpsertsNewEvent() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let env = makeEnvelope(title: "Partner's event")
        try await gateway.saveEvent(env)
        await coord.handleIncomingZoneChange()
        let stored = try ctx.fetch(FetchDescriptor<CalendarEvent>())
        #expect(stored.count == 1)
        #expect(stored.first?.title == "Partner's event")
        #expect(stored.first?.addedByUserID == "_alice")
    }

    @Test func handleIncomingZoneChangeUpdatesExistingEvent() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let id = UUID()
        let event = CalendarEvent()
        event.id = id
        event.title = "Old"
        event.addedByUserID = "_alice"
        event.addedByName = "Alice"
        ctx.insert(event)
        try ctx.save()
        let env = makeEnvelope(id: id, title: "Updated")
        try await gateway.saveEvent(env)
        await coord.handleIncomingZoneChange()
        let stored = try ctx.fetch(FetchDescriptor<CalendarEvent>())
        #expect(stored.count == 1)
        #expect(stored.first?.title == "Updated")
    }

    @Test func handleIncomingZoneChangeDeletesLocalEvent() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let id = UUID()
        let event = CalendarEvent()
        event.id = id
        event.addedByUserID = "_alice"
        event.addedByName = "Alice"
        ctx.insert(event)
        try ctx.save()
        try await gateway.deleteEvent(id: id)
        await coord.handleIncomingZoneChange()
        let stored = try ctx.fetch(FetchDescriptor<CalendarEvent>())
        #expect(stored.isEmpty)
    }

    @Test func ensureSubscriptionDelegatesToGateway() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        await coord.ensureSubscription()
        let ensured = await gateway.subscriptionEnsured
        #expect(ensured)
    }

    @Test @MainActor
    func logGhostEventsNeverDeletesAnything() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let ghost = CalendarEvent()               // empty title, empty addedByUserID
        let real = CalendarEvent()
        real.title = "Rachna Session"
        real.addedByUserID = "userA"
        ctx.insert(ghost)
        ctx.insert(real)
        try ctx.save()

        coord.logGhostEvents()

        let all = try ctx.fetch(FetchDescriptor<CalendarEvent>())
        #expect(all.count == 2)                            // ghost NOT deleted locally
        let deletedIDs = await gateway.deletedIDs
        #expect(deletedIDs.isEmpty)                        // NO CloudKit delete issued
    }

    @Test @MainActor
    func reconcileRestoresMissingEventWithoutTouchingOthers() async throws {
        // Cloud has X and Y; local only has Y (with a local title edit).
        let (coord, ctx, gateway) = try makeCoordinator()
        let x = makeEnvelope(title: "Lost event")
        let y = makeEnvelope(title: "Cloud title")
        try await gateway.saveEvent(x)
        try await gateway.saveEvent(y)
        let localY = CalendarEvent()
        localY.id = y.id
        localY.title = "Local edit"
        localY.addedByUserID = "userA"
        ctx.insert(localY)
        try ctx.save()

        await coord.reconcileMissingEvents()

        let all = try ctx.fetch(FetchDescriptor<CalendarEvent>())
        #expect(all.count == 2)                                     // X restored
        #expect(all.first { $0.id == x.id }?.title == "Lost event")
        #expect(all.first { $0.id == y.id }?.title == "Local edit") // never overwrites
    }

    @Test @MainActor
    func reconcileNeverDeletes() async throws {
        // Local has Z; cloud is empty — Z must survive (add-only, never delete).
        let (coord, ctx, gateway) = try makeCoordinator()
        let z = CalendarEvent()
        z.title = "Keep me"
        z.addedByUserID = "userA"
        ctx.insert(z)
        try ctx.save()

        await coord.reconcileMissingEvents()

        #expect(try ctx.fetch(FetchDescriptor<CalendarEvent>()).count == 1)
        let deletedIDs = await gateway.deletedIDs
        #expect(deletedIDs.isEmpty)
    }

    @Test @MainActor
    func incomingUpsertUpdatesEveryDuplicateCopy() async throws {
        // Mirror resets can leave several rows sharing one id; upsert must refresh ALL
        // of them so whichever copy a display surface picks is never stale.
        let (coord, ctx, gateway) = try makeCoordinator()
        let sharedID = UUID()
        for _ in 0..<2 {
            let row = CalendarEvent()
            row.id = sharedID
            row.title = "Old"
            row.addedByUserID = "_alice"
            ctx.insert(row)
        }
        try ctx.save()
        try await gateway.saveEvent(makeEnvelope(id: sharedID, title: "Updated"))

        await coord.handleIncomingZoneChange()

        let rows = try ctx.fetch(FetchDescriptor<CalendarEvent>())
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0.title == "Updated" })
    }

    @Test @MainActor
    func tombstoneRemovesEveryDuplicateCopy() async throws {
        // Tombstone-driven deletion is legit (record already gone from the zone) and
        // must remove every same-id copy, else a mirror-reset duplicate lingers forever.
        let (coord, ctx, gateway) = try makeCoordinator()
        let sharedID = UUID()
        for _ in 0..<2 {
            let row = CalendarEvent()
            row.id = sharedID
            row.title = "Doomed"
            row.addedByUserID = "_alice"
            ctx.insert(row)
        }
        try ctx.save()
        try await gateway.deleteEvent(id: sharedID)

        await coord.handleIncomingZoneChange()

        #expect(try ctx.fetch(FetchDescriptor<CalendarEvent>()).isEmpty)
    }

    @Test @MainActor
    func reconcileRunsOnlyOncePerCoordinator() async throws {
        // Second call is a no-op: cloud gains X after the first call, but no re-fetch happens.
        let (coord, ctx, gateway) = try makeCoordinator()
        await coord.reconcileMissingEvents()
        try await gateway.saveEvent(makeEnvelope(title: "Added later"))

        await coord.reconcileMissingEvents()

        #expect(try ctx.fetch(FetchDescriptor<CalendarEvent>()).isEmpty)
    }

    @Test func savingEventWritesPingToPartnerSlot() async throws {
        let ctx = ModelContext(sharedCalendarTestContainer)
        let ping = InMemoryCalendarPingGateway()
        let coord = CalendarCoordinator(
            modelContext: ctx, gateway: InMemoryCalendarGateway(),
            pingGateway: ping, iAmPartnerA: true, zoneOwner: "OWNER", myDisplayName: "Anish")
        let event = CalendarEvent()
        event.title = "Dinner"
        try await coord.saveEvent(event)
        // The ping fires in a detached Task; poll briefly so the test isn't flaky.
        for _ in 0..<50 where ping.writtenSlots.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(ping.writtenSlots == ["duet-calping-b-OWNER"])
        #expect(ping.lastPing?.adderDisplayName == "Anish")
    }
}
