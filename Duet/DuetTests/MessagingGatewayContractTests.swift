// Duet/DuetTests/MessagingGatewayContractTests.swift
@testable import Duet
import Foundation
import Testing

struct MessagingGatewayContractTests {
    private func sampleMessage() -> MessageEnvelope {
        MessageEnvelope(
            id: UUID(), threadID: UUID(),
            senderUserRecordName: "_alice",
            senderDisplayName: "Alice", threadDisplayName: "Just Chat",
            sentAt: Date(), contentKindRaw: "text",
            ciphertext: Data([0x01, 0x02]), nonce: Data(repeating: 0, count: 12),
            assetRef: nil, assetSize: nil
        )
    }

    @Test func saveAndFetchMessageRoundTrips() async throws {
        let gw = InMemoryMessagingGateway()
        let m = sampleMessage()
        try await gw.saveMessage(m)
        let changes = try await gw.fetchChanges(since: nil)
        #expect(changes.messages.contains(m))
    }

    @Test func deleteThreadRecordsRemovesOnlyNamedRecords() async throws {
        let gw = InMemoryMessagingGateway()
        let keep = sampleMessage()
        let drop = sampleMessage()
        try await gw.saveMessage(keep)
        try await gw.saveMessage(drop)

        try await gw.deleteThreadRecords(recordNames: [drop.id.uuidString])

        let changes = try await gw.fetchChanges(since: nil)
        #expect(changes.messages.contains(keep))
        #expect(!changes.messages.contains(drop))
    }

    @Test func deleteThreadRecordsIgnoresMissingNames() async throws {
        let gw = InMemoryMessagingGateway()
        // No throw for names that don't exist (best-effort delete).
        try await gw.deleteThreadRecords(recordNames: [UUID().uuidString, "not-a-uuid"])
    }

    @Test func saveAssetReturnsIDAndFetchReturnsURL() async throws {
        let gw = InMemoryMessagingGateway()
        let tmp = FileManager.default.temporaryDirectory.appending(path: "asset-\(UUID().uuidString).bin")
        try Data(repeating: 0xAA, count: 100).write(to: tmp)

        let id = try await gw.saveEncryptedAsset(localFileURL: tmp)
        let url = try await gw.fetchEncryptedAsset(recordID: id)
        #expect(try Data(contentsOf: url) == Data(repeating: 0xAA, count: 100))
    }

    @Test func fetchAssetMissingThrows() async throws {
        let gw = InMemoryMessagingGateway()
        await #expect(throws: MessagingGatewayError.assetNotFound) {
            _ = try await gw.fetchEncryptedAsset(recordID: "does-not-exist")
        }
    }

    @Test func saveErrorFiresOnceThenClears() async throws {
        let gw = InMemoryMessagingGateway()
        // .assetNotFound is used as a stand-in — the fixture checks any non-nil saveError
        // without inspecting the case. The important behaviour is the one-shot clear.
        await gw.injectSaveError(.assetNotFound)
        let m = sampleMessage()
        await #expect(throws: MessagingGatewayError.assetNotFound) {
            try await gw.saveMessage(m)
        }
        // Error cleared — second call succeeds
        try await gw.saveMessage(m)
        let changes = try await gw.fetchChanges(since: nil)
        #expect(changes.messages.contains(m))
    }

    @Test func ensureMessageSubscriptionIsIdempotent() async throws {
        let gw = InMemoryMessagingGateway()
        try await gw.ensureMessageSubscription()
        try await gw.ensureMessageSubscription()
        let ensured = await gw.subscriptionEnsured
        #expect(ensured)
    }
}
