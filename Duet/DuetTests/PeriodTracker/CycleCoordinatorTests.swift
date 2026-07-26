// Duet/Duet/DuetTests/PeriodTracker/CycleCoordinatorTests.swift
@testable import Duet
import CryptoKit
import Foundation
import SwiftData
import Testing

@MainActor
struct CycleCoordinatorTests {

    private func makeCoordinator(
        myUserID: String = "_alice",
        myDisplayName: String = "Alice",
        partnerDisplayName: String = "Bob"
    ) throws -> (CycleCoordinator, ModelContext, InMemoryCycleGateway) {
        let ctx = sharedCycleTestContainer.mainContext
        try ctx.fetch(FetchDescriptor<CycleEvent>()).forEach { ctx.delete($0) }
        try ctx.fetch(FetchDescriptor<CycleSettings>()).forEach { ctx.delete($0) }
        try ctx.save()

        let gateway = InMemoryCycleGateway()
        let myKey = Curve25519.KeyAgreement.PrivateKey()
        let partnerKey = Curve25519.KeyAgreement.PrivateKey()
        let session = MessageCryptoSession(
            myPrivateKey: myKey,
            partnerPublicKey: partnerKey.publicKey,
            partnershipID: UUID(),
            keychain: InMemoryKeychain()
        )
        let coord = CycleCoordinator(
            modelContext: ctx,
            gateway: gateway,
            cryptoSession: session,
            myUserID: myUserID,
            myDisplayName: myDisplayName,
            partnerDisplayName: partnerDisplayName
        )
        return (coord, ctx, gateway)
    }

    private let cal = Calendar(identifier: .gregorian)
    private func day(_ offset: Int) -> Date {
        cal.startOfDay(for: cal.date(byAdding: .day, value: offset, to: Date())!)
    }

    // MARK: - setupIfNeeded

    @Test func setupIfNeeded_createsOnlyOwnSettings() throws {
        let (coord, ctx, _) = try makeCoordinator()
        try coord.setupIfNeeded()
        let all = try ctx.fetch(FetchDescriptor<CycleSettings>())
        #expect(all.count == 1)
        #expect(all.first?.ownerUserID == "_alice")
    }

    @Test func setupIfNeeded_doesNotDuplicateSettings() throws {
        let (coord, ctx, _) = try makeCoordinator()
        try coord.setupIfNeeded()
        try coord.setupIfNeeded()
        let all = try ctx.fetch(FetchDescriptor<CycleSettings>())
        #expect(all.count == 1)
    }

    // MARK: - period events

    @Test func logPeriodStart_createsPeriodStartEvent() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.logPeriodStart(date: Date())
        let all = try ctx.fetch(FetchDescriptor<CycleEvent>())
        #expect(all.count == 1)
        #expect(all.first?.typeRaw == CycleEventType.periodStart.rawValue)
        #expect(all.first?.ownerUserID == "_alice")
    }

    @Test func logPeriodEnd_createsPeriodEndEvent() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.logPeriodEnd(date: Date())
        let all = try ctx.fetch(FetchDescriptor<CycleEvent>())
        #expect(all.first?.typeRaw == CycleEventType.periodEnd.rawValue)
    }

    // MARK: - upsertDailyLog

    @Test func upsertDailyLog_createsNewLogForDate() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.upsertDailyLog(date: Date(), payload: CycleEventPayload(moodRaw: "good"))
        let all = try ctx.fetch(FetchDescriptor<CycleEvent>())
        #expect(all.count == 1)
        #expect(all.first?.typeRaw == CycleEventType.dailyLog.rawValue)
    }

    @Test func upsertDailyLog_updatesExistingLogOnSameDay() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.upsertDailyLog(date: Date(), payload: CycleEventPayload(moodRaw: "good"))
        try await coord.upsertDailyLog(date: Date(), payload: CycleEventPayload(moodRaw: "low"))
        let all = try ctx.fetch(FetchDescriptor<CycleEvent>())
        #expect(all.count == 1) // no duplicate
        let payload = coord.decryptedPayload(for: all.first!)
        #expect(payload.moodRaw == "low")
    }

    @Test func upsertDailyLog_encryptsPayload() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.upsertDailyLog(date: Date(), payload: CycleEventPayload(notes: "private note"))
        let stored = try ctx.fetch(FetchDescriptor<CycleEvent>()).first!
        #expect(!stored.payloadCiphertext.isEmpty)
        #expect(stored.payloadNonce != Data())
        let cipherStr = String(bytes: stored.payloadCiphertext, encoding: .utf8) ?? ""
        #expect(!cipherStr.contains("private note"))
    }

    @Test func decryptedPayload_roundTripsCorrectly() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let payload = CycleEventPayload(flowRaw: "medium", moodRaw: "good", notes: "ok")
        try await coord.upsertDailyLog(date: Date(), payload: payload)
        let stored = try ctx.fetch(FetchDescriptor<CycleEvent>()).first!
        #expect(coord.decryptedPayload(for: stored) == payload)
    }

    // MARK: - partner filtering

    @Test func partnerEvents_filteredByPartnerUserID() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.logPeriodStart(date: Date())
        let bobEvent = CycleEvent()
        bobEvent.ownerUserID = "_bob"
        bobEvent.typeRaw = CycleEventType.periodStart.rawValue
        bobEvent.eventDate = day(0)
        ctx.insert(bobEvent); try ctx.save()
        #expect(coord.myEvents().count == 1)
        #expect(coord.partnerEvents().count == 1)
        #expect(coord.partnerEvents().first?.ownerUserID == "_bob")
    }

    // MARK: - handleIncomingZoneChange

    @Test func handleIncomingZoneChange_upsertsPartnerEvents() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let env = CycleEventEnvelope(
            id: UUID(), ownerUserID: "_bob", eventDate: day(0),
            typeRaw: CycleEventType.periodStart.rawValue, createdAt: Date(),
            payloadCiphertext: Data(), payloadNonce: Data()
        )
        await gateway.seedEvent(env)
        await coord.handleIncomingZoneChange()
        let all = try ctx.fetch(FetchDescriptor<CycleEvent>())
        #expect(all.count == 1)
        #expect(all.first?.ownerUserID == "_bob")
    }

    @Test func handleIncomingZoneChange_populatesDecryptedPayloadCache() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        let payload = CycleEventPayload(moodRaw: "great", notes: "partner note")
        let json = try JSONEncoder().encode(payload)
        let (cipher, nonce) = try coord.cryptoSession.seal(json)
        let env = CycleEventEnvelope(
            id: UUID(), ownerUserID: "_bob", eventDate: day(0),
            typeRaw: CycleEventType.dailyLog.rawValue, createdAt: Date(),
            payloadCiphertext: cipher, payloadNonce: nonce
        )
        await gateway.seedEvent(env)
        await coord.handleIncomingZoneChange()
        #expect(coord.decryptedPayloads[env.id] == payload)
    }

    // MARK: - care cards

    private func seedPartnerSettings(_ gateway: InMemoryCycleGateway, ttc: Bool = false, share: Bool = true) async {
        let env = CycleSettingsEnvelope(
            id: UUID(), ownerUserID: "_bob", tracksOwnCycle: true, setupCompleted: true,
            averageCycleLength: 28, averagePeriodLength: 5, ttcModeEnabled: ttc,
            shareWithPartner: share, showOnSharedCalendar: false, partnerCareCardsEnabled: true,
            partnerNotifyPeriodStart: true, partnerNotifyFertileWindow: false, createdAt: Date()
        )
        await gateway.seedSettings(env)
    }

    @Test func partnerCareCard_periodStartTrigger() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        await seedPartnerSettings(gateway)
        let env = CycleEventEnvelope(
            id: UUID(), ownerUserID: "_bob", eventDate: day(0),
            typeRaw: CycleEventType.periodStart.rawValue, createdAt: Date(),
            payloadCiphertext: Data(), payloadNonce: Data()
        )
        await gateway.seedEvent(env)
        await coord.handleIncomingZoneChange()
        let card = coord.partnerCareCard(for: Date())
        #expect(card?.trigger == .periodStarted)
    }

    @Test func partnerCareCard_pmsWindowTrigger() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        await seedPartnerSettings(gateway)
        // Period start 25 days ago: nextPeriod = +28 = 3 days from now → within PMS window (next-5..next-1)
        let env = CycleEventEnvelope(
            id: UUID(), ownerUserID: "_bob", eventDate: day(-25),
            typeRaw: CycleEventType.periodStart.rawValue, createdAt: Date(),
            payloadCiphertext: Data(), payloadNonce: Data()
        )
        await gateway.seedEvent(env)
        await coord.handleIncomingZoneChange()
        let card = coord.partnerCareCard(for: Date())
        #expect(card?.trigger == .pmsWindow)
    }

    @Test func partnerCareCard_noCardOutsideTriggerWindows() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        await seedPartnerSettings(gateway)
        // Period start 10 days ago: follicular phase, clear of period (0-4), PMS (23-27), fertile (TTC off = no card)
        let env = CycleEventEnvelope(
            id: UUID(), ownerUserID: "_bob", eventDate: day(-10),
            typeRaw: CycleEventType.periodStart.rawValue, createdAt: Date(),
            payloadCiphertext: Data(), payloadNonce: Data()
        )
        await gateway.seedEvent(env)
        await coord.handleIncomingZoneChange()
        let card = coord.partnerCareCard(for: Date())
        #expect(card == nil)
    }
}
