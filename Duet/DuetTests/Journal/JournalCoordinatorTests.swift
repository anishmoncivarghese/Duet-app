// Duet/Duet/DuetTests/Journal/JournalCoordinatorTests.swift
@testable import Duet
import CryptoKit
import Foundation
import SwiftData
import Testing

@MainActor
struct JournalCoordinatorTests {

    private func makeCoordinator(
        myUserID: String = "_alice",
        myDisplayName: String = "Alice"
    ) throws -> (JournalCoordinator, ModelContext, InMemoryJournalGateway) {
        let ctx = sharedJournalTestContainer.mainContext
        // Clear all data for test isolation
        try ctx.fetch(FetchDescriptor<JournalEntry>()).forEach { ctx.delete($0) }
        try ctx.save()

        let gateway = InMemoryJournalGateway()
        let myKey = Curve25519.KeyAgreement.PrivateKey()
        let partnerKey = Curve25519.KeyAgreement.PrivateKey()
        let session = MessageCryptoSession(
            myPrivateKey: myKey,
            partnerPublicKey: partnerKey.publicKey,
            partnershipID: UUID(),
            keychain: InMemoryKeychain()
        )
        let coord = JournalCoordinator(
            modelContext: ctx,
            gateway: gateway,
            cryptoSession: session,
            myUserID: myUserID,
            myDisplayName: myDisplayName
        )
        return (coord, ctx, gateway)
    }

    // MARK: - createOrOpenEntry

    @Test func createOrOpenEntry_createsNewEntryForToday() throws {
        let (coord, ctx, _) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        let all = try ctx.fetch(FetchDescriptor<JournalEntry>())
        #expect(all.count == 1)
        #expect(entry.authorUserID == "_alice")
        #expect(Calendar.current.isDateInToday(entry.entryDate))
    }

    @Test func createOrOpenEntry_returnsExistingEntryForToday() throws {
        let (coord, _, _) = try makeCoordinator()
        let e1 = try coord.createOrOpenEntry(for: Date())
        let e2 = try coord.createOrOpenEntry(for: Date())
        #expect(e1.id == e2.id)
    }

    @Test func createOrOpenEntry_createsRetroactiveEntryForPastDate() throws {
        let (coord, ctx, _) = try makeCoordinator()
        let pastDate = Calendar.current.date(byAdding: .day, value: -3, to: Date())!
        let entry = try coord.createOrOpenEntry(for: pastDate)
        let all = try ctx.fetch(FetchDescriptor<JournalEntry>())
        #expect(all.count == 1)
        #expect(entry.isRetroactive == true)
    }

    @Test func createOrOpenEntry_populatesDecryptedBodyCache() throws {
        let (coord, _, _) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        #expect(coord.decryptedBody(for: entry) == "")
    }

    // MARK: - appendText + separator

    @Test func appendText_noSeparatorOnFirstWrite() async throws {
        let (coord, _, _) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        try await coord.appendText("Hello world", to: entry)
        let body = coord.decryptedBody(for: entry)
        #expect(body == "Hello world")
        #expect(!body.contains("—"))
    }

    @Test func appendText_noSeparatorWithinSameSession() async throws {
        let (coord, _, _) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        try await coord.appendText("Morning thought", to: entry)
        try await coord.appendText(". More text", to: entry)
        let body = coord.decryptedBody(for: entry)
        #expect(body == "Morning thought. More text")
    }

    @Test func appendText_noOpForEmptyString() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        try await coord.appendText("", to: entry)
        let saved = await gateway.entries
        #expect(saved.isEmpty) // empty append: no gateway call
    }

    @Test func appendText_insertsTimeSeparatorAfter2HourGap() async throws {
        let (coord, _, _) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        try await coord.appendText("Morning", to: entry)
        entry.lastAppendedAt = Date().addingTimeInterval(-7201)
        try await coord.appendText("Evening", to: entry)
        let body = coord.decryptedBody(for: entry)
        #expect(body.contains("—"))
        #expect(body.hasPrefix("Morning"))
        #expect(body.hasSuffix("Evening"))
    }

    @Test func appendText_encryptsBody() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        try await coord.appendText("Secret text", to: entry)
        let stored = try ctx.fetch(FetchDescriptor<JournalEntry>()).first!
        #expect(!stored.bodyCiphertext.isEmpty)
        #expect(stored.bodyNonce != Data())
        let cipherStr = String(bytes: stored.bodyCiphertext, encoding: .utf8)
        #expect(cipherStr != "Secret text")
    }

    @Test func decryptedBody_roundTripsCorrectly() async throws {
        let (coord, _, _) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        try await coord.appendText("Round trip test", to: entry)
        #expect(coord.decryptedBody(for: entry) == "Round trip test")
    }

    @Test func bodyNonce_rotatesOnEachSave() async throws {
        let (coord, _, _) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        try await coord.appendText("First", to: entry)
        let nonce1 = entry.bodyNonce
        try await coord.appendText(" Second", to: entry)
        let nonce2 = entry.bodyNonce
        #expect(nonce1 != nonce2)
    }

    // MARK: - setMood

    @Test func setMood_persistsMoodRaw() async throws {
        let (coord, _, _) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        try await coord.setMood(.happy, on: entry)
        #expect(entry.moodRaw == "happy")
    }

    @Test func setMood_doesNotResetAppendedAtClock() async throws {
        let (coord, _, _) = try makeCoordinator()
        let entry = try coord.createOrOpenEntry(for: Date())
        try await coord.appendText("Hello", to: entry)
        let appendedAt = entry.lastAppendedAt
        try await coord.setMood(.happy, on: entry)
        #expect(entry.lastAppendedAt == appendedAt)
    }

    // MARK: - fetchEntries

    @Test func fetchEntries_returnsBothAuthorsForDate() throws {
        let (coord, ctx, _) = try makeCoordinator()
        let today = Calendar.current.startOfDay(for: Date())
        let e1 = JournalEntry(); e1.authorUserID = "_alice"; e1.entryDate = today
        let e2 = JournalEntry(); e2.authorUserID = "_bob";   e2.entryDate = today
        ctx.insert(e1); ctx.insert(e2); try ctx.save()
        let fetched = try coord.fetchEntries(for: Date())
        #expect(fetched.count == 2)
    }

    // MARK: - handleIncomingZoneChange

    @Test func handleIncomingZoneChange_upsertsPartnerEntry() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let env = JournalEntryEnvelope(
            id: UUID(), authorUserID: "_bob", authorName: "Bob",
            entryDate: Calendar.current.startOfDay(for: Date()),
            createdAt: Date(), lastEditedAt: Date(), lastAppendedAt: Date(),
            moodRaw: "happy", bodyCiphertext: Data(), bodyNonce: Data()
        )
        await gateway.seed(env)
        await coord.handleIncomingZoneChange()
        let all = try ctx.fetch(FetchDescriptor<JournalEntry>())
        #expect(all.count == 1)
        #expect(all.first?.authorUserID == "_bob")
    }

    @Test func handleIncomingZoneChange_populatesDecryptedBodyCache() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        let plaintext = "Partner's entry"
        let (cipher, nonce) = try coord.cryptoSession.seal(Data(plaintext.utf8))
        let env = JournalEntryEnvelope(
            id: UUID(), authorUserID: "_bob", authorName: "Bob",
            entryDate: Calendar.current.startOfDay(for: Date()),
            createdAt: Date(), lastEditedAt: Date(), lastAppendedAt: Date(),
            moodRaw: "", bodyCiphertext: cipher, bodyNonce: nonce
        )
        await gateway.seed(env)
        await coord.handleIncomingZoneChange()
        #expect(coord.decryptedBodies[env.id] == plaintext)
    }

    // MARK: - Journal streak
    // Streak tests require PointsLedgerEntry in the container. That type conflicts with
    // ChoreCompletionServiceTests' per-test containers (two-container brk #1 crash when both
    // run in the same process). Streak logic is covered by ChoresCoordinator tests.
    // These tests are intentionally omitted — see issues.md for the two-container pitfall.

    // MARK: - onThisDayEntry

    @Test func onThisDayEntry_returnsEntryFromOneYearAgo() throws {
        let (coord, ctx, _) = try makeCoordinator()
        let oneYearAgo = Calendar.current.date(byAdding: .year, value: -1, to: Date())!
        let target = Calendar.current.startOfDay(for: oneYearAgo)
        let old = JournalEntry()
        old.authorUserID = "_alice"
        old.entryDate = target
        ctx.insert(old); try ctx.save()
        let result = try coord.onThisDayEntry(for: Date())
        #expect(result?.id == old.id)
    }

    @Test func onThisDayEntry_returnsNilWhenNoEntryLastYear() throws {
        let (coord, _, _) = try makeCoordinator()
        #expect(try coord.onThisDayEntry(for: Date()) == nil)
    }

    @Test func onThisDayEntry_handlesLeapYearBoundary() throws {
        let (coord, ctx, _) = try makeCoordinator()
        let leapDay = Calendar.current.date(from: DateComponents(year: 2024, month: 2, day: 29))!
        let entry = JournalEntry()
        entry.authorUserID = "_alice"
        entry.entryDate = Calendar.current.startOfDay(for: leapDay)
        ctx.insert(entry); try ctx.save()
        let dayAfterLeapDayNextYear = Calendar.current.date(from: DateComponents(year: 2025, month: 2, day: 28))!
        #expect(try coord.onThisDayEntry(for: dayAfterLeapDayNextYear) == nil)
    }

    // MARK: - datesWithEntries

    @Test func datesWithEntries_returnsAllEntryDates() throws {
        let (coord, ctx, _) = try makeCoordinator()
        let d1 = Calendar.current.startOfDay(for: Date())
        let d2 = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: -1, to: Date())!)
        let e1 = JournalEntry(); e1.entryDate = d1; ctx.insert(e1)
        let e2 = JournalEntry(); e2.entryDate = d2; ctx.insert(e2)
        try ctx.save()
        let dates = try coord.datesWithEntries()
        #expect(dates.contains(d1))
        #expect(dates.contains(d2))
    }
}
