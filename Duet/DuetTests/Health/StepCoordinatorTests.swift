// Duet/Duet/DuetTests/Health/StepCoordinatorTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct StepCoordinatorTests {

    private func makeCoordinator(
        myUserID: String = "_alice",
        myDisplayName: String = "Alice",
        partnerDisplayName: String = "Bob",
        iAmPartnerA: Bool = true
    ) throws -> (StepCoordinator, ModelContext, InMemoryStepGateway) {
        let ctx = sharedStepTestContainer.mainContext
        try ctx.fetch(FetchDescriptor<StepEntry>()).forEach { ctx.delete($0) }
        try ctx.fetch(FetchDescriptor<PointsLedgerEntry>()).forEach { ctx.delete($0) }
        try ctx.save()

        let gateway = InMemoryStepGateway()
        let coord = StepCoordinator(
            modelContext: ctx,
            gateway: gateway,
            myUserID: myUserID,
            myDisplayName: myDisplayName,
            partnerDisplayName: partnerDisplayName,
            iAmPartnerA: iAmPartnerA
        )
        return (coord, ctx, gateway)
    }

    private let cal = Calendar.current
    private var today: Date { cal.startOfDay(for: Date()) }

    private func setLocalEntry(
        _ coord: StepCoordinator, _ ctx: ModelContext,
        owner: String = "_alice", count: Int, goal: Int, pointsAwarded: Bool = false
    ) throws {
        try coord.setupIfNeeded()
        let uid = owner
        let e = try ctx.fetch(FetchDescriptor<StepEntry>(
            predicate: #Predicate { $0.ownerUserID == uid })).first!
        e.stepCount = count
        e.stepGoal = goal
        e.pointsAwarded = pointsAwarded
        try ctx.save()
    }

    // MARK: - setupIfNeeded

    @Test func setupIfNeeded_createsOwnEntryForToday() throws {
        let (coord, ctx, _) = try makeCoordinator()
        try coord.setupIfNeeded()
        let all = try ctx.fetch(FetchDescriptor<StepEntry>())
        #expect(all.count == 1)
        #expect(all.first?.ownerUserID == "_alice")
        #expect(all.first?.date == today)
    }

    @Test func setupIfNeeded_doesNotDuplicate() throws {
        let (coord, ctx, _) = try makeCoordinator()
        try coord.setupIfNeeded()
        try coord.setupIfNeeded()
        let all = try ctx.fetch(FetchDescriptor<StepEntry>())
        #expect(all.count == 1)
    }

    // MARK: - updateGoal

    @Test func updateGoal_persistsAndPushes() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        try coord.setupIfNeeded()
        try await coord.updateGoal(12_000)
        let e = try ctx.fetch(FetchDescriptor<StepEntry>()).first!
        #expect(e.stepGoal == 12_000)
        let pushed = await gateway.savedEntry(for: e.id)
        #expect(pushed?.stepGoal == 12_000)
    }

    @Test func updateGoal_doesNotResetPointsAwardedFlag() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try setLocalEntry(coord, ctx, count: 11_000, goal: 10_000, pointsAwarded: true)
        try await coord.updateGoal(15_000)
        let e = try ctx.fetch(FetchDescriptor<StepEntry>()).first!
        #expect(e.pointsAwarded == true)
        #expect(e.stepGoal == 15_000)
    }

    // MARK: - checkAndAwardPoints

    @Test func checkAndAwardPoints_awardsWhenGoalHit() throws {
        let (coord, ctx, _) = try makeCoordinator()
        try setLocalEntry(coord, ctx, count: 10_500, goal: 10_000)
        coord.checkAndAwardPoints()
        let e = try ctx.fetch(FetchDescriptor<StepEntry>()).first!
        #expect(e.pointsAwarded == true)
    }

    @Test func checkAndAwardPoints_doesNotDoubleAward() throws {
        let (coord, ctx, _) = try makeCoordinator()
        try setLocalEntry(coord, ctx, count: 10_500, goal: 10_000)
        coord.checkAndAwardPoints()
        let firstUpdatedAt = try ctx.fetch(FetchDescriptor<StepEntry>()).first!.updatedAt
        coord.checkAndAwardPoints()
        let e = try ctx.fetch(FetchDescriptor<StepEntry>()).first!
        #expect(e.pointsAwarded == true)
        #expect(e.updatedAt == firstUpdatedAt)
    }

    @Test func checkAndAwardPoints_doesNotAwardWhenBelowGoal() throws {
        let (coord, ctx, _) = try makeCoordinator()
        try setLocalEntry(coord, ctx, count: 4_000, goal: 10_000)
        coord.checkAndAwardPoints()
        let e = try ctx.fetch(FetchDescriptor<StepEntry>()).first!
        #expect(e.pointsAwarded == false)
    }

    @Test func checkAndAwardPoints_locksAfterGoalChangeUp() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try setLocalEntry(coord, ctx, count: 10_500, goal: 10_000)
        coord.checkAndAwardPoints()
        #expect(try ctx.fetch(FetchDescriptor<StepEntry>()).first!.pointsAwarded == true)
        try await coord.updateGoal(20_000)
        coord.checkAndAwardPoints()
        let e = try ctx.fetch(FetchDescriptor<StepEntry>()).first!
        #expect(e.pointsAwarded == true)
    }

    // MARK: - partnerCareCard

    @Test func partnerCareCard_shownWhenWithin2000Steps() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        let env = StepEntryEnvelope(
            id: UUID(), ownerUserID: "_bob", date: today,
            stepCount: 8_500, stepGoal: 10_000, pointsAwarded: false,
            updatedAt: Date(), createdAt: Date()
        )
        await gateway.seed(env)
        await coord.handleIncomingZoneChange()
        let card = coord.partnerCareCard()
        #expect(card != nil)
        #expect(card?.stepsRemaining == 1_500)
        #expect(card?.partnerName == "Bob")
    }

    @Test func partnerCareCard_hiddenWhenGoalAlreadyHit() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        let env = StepEntryEnvelope(
            id: UUID(), ownerUserID: "_bob", date: today,
            stepCount: 10_200, stepGoal: 10_000, pointsAwarded: true,
            updatedAt: Date(), createdAt: Date()
        )
        await gateway.seed(env)
        await coord.handleIncomingZoneChange()
        #expect(coord.partnerCareCard() == nil)
    }

    @Test func partnerCareCard_hiddenWhenFarFromGoal() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        let env = StepEntryEnvelope(
            id: UUID(), ownerUserID: "_bob", date: today,
            stepCount: 3_000, stepGoal: 10_000, pointsAwarded: false,
            updatedAt: Date(), createdAt: Date()
        )
        await gateway.seed(env)
        await coord.handleIncomingZoneChange()
        #expect(coord.partnerCareCard() == nil)
    }

    // MARK: - handleIncomingZoneChange

    @Test func handleIncomingZoneChange_upsertsPartnerEntry() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let env = StepEntryEnvelope(
            id: UUID(), ownerUserID: "_bob", date: today,
            stepCount: 6_000, stepGoal: 8_000, pointsAwarded: false,
            updatedAt: Date(), createdAt: Date()
        )
        await gateway.seed(env)
        await coord.handleIncomingZoneChange()
        let uid = "_bob"
        let partner = try ctx.fetch(FetchDescriptor<StepEntry>(
            predicate: #Predicate { $0.ownerUserID == uid })).first
        #expect(partner?.stepCount == 6_000)
        #expect(partner?.stepGoal == 8_000)
    }

    @Test func handleIncomingZoneChange_doesNotOverwriteOwnEntry() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        try setLocalEntry(coord, ctx, count: 9_000, goal: 10_000)
        let uid = "_alice"
        let mine = try ctx.fetch(FetchDescriptor<StepEntry>(
            predicate: #Predicate { $0.ownerUserID == uid })).first!
        let env = StepEntryEnvelope(
            id: mine.id, ownerUserID: "_alice", date: today,
            stepCount: 2_000, stepGoal: 10_000, pointsAwarded: false,
            updatedAt: mine.updatedAt.addingTimeInterval(-60), createdAt: mine.createdAt
        )
        await gateway.seed(env)
        await coord.handleIncomingZoneChange()
        let after = try ctx.fetch(FetchDescriptor<StepEntry>(
            predicate: #Predicate { $0.ownerUserID == uid })).first!
        #expect(after.stepCount == 9_000)
    }
}
