// Duet/DuetTests/Fixtures/InMemoryMessagingGateway.swift
@testable import Duet
import CloudKit
import Foundation

actor InMemoryMessagingGateway: MessagingGateway {
    private(set) var messages: [UUID: MessageEnvelope] = [:]
    private(set) var threads: [UUID: ThreadEnvelope] = [:]
    private(set) var memories: [UUID: MemoryEnvelope] = [:]
    private(set) var reactions: [UUID: ReactionEnvelope] = [:]
    private(set) var assetStore: [String: Data] = [:]
    private(set) var subscriptionEnsured = false

    // Error injection (one-shot).
    var saveError: MessagingGatewayError?
    var fetchAssetError: MessagingGatewayError?

    func saveMessage(_ envelope: MessageEnvelope) async throws {
        if let e = saveError { saveError = nil; throw e }
        messages[envelope.id] = envelope
    }
    func saveThread(_ envelope: ThreadEnvelope) async throws {
        if let e = saveError { saveError = nil; throw e }
        threads[envelope.id] = envelope
    }
    func saveMemory(_ envelope: MemoryEnvelope) async throws {
        if let e = saveError { saveError = nil; throw e }
        memories[envelope.id] = envelope
    }
    func saveReaction(_ envelope: ReactionEnvelope) async throws {
        if let e = saveError { saveError = nil; throw e }
        reactions[envelope.id] = envelope
    }
    func saveEncryptedAsset(localFileURL: URL) async throws -> String {
        if let e = saveError { saveError = nil; throw e }
        let id = UUID().uuidString
        assetStore[id] = try Data(contentsOf: localFileURL)
        return id
    }
    func fetchEncryptedAsset(recordID: String) async throws -> URL {
        if let e = fetchAssetError { fetchAssetError = nil; throw e }
        guard let bytes = assetStore[recordID] else { throw MessagingGatewayError.assetNotFound }
        let url = FileManager.default.temporaryDirectory
            .appending(path: "in-memory-asset-\(UUID().uuidString)")
        try bytes.write(to: url)
        return url
    }
    func fetchChanges(since: Data?) async throws -> ZoneChanges {
        ZoneChanges(
            messages: Array(messages.values),
            threads: Array(threads.values),
            memories: Array(memories.values),
            reactions: Array(reactions.values),
            newToken: nil  // nil = no prior token; live gateway returns serialised CKServerChangeToken
        )
    }
    func ensureMessageSubscription() async throws { subscriptionEnsured = true }
    func deleteReaction(id: UUID) async throws { reactions.removeValue(forKey: id) }
    func deleteThreadRecords(recordNames: [String]) async throws {
        for name in recordNames {
            assetStore.removeValue(forKey: name)
            guard let id = UUID(uuidString: name) else { continue }
            messages.removeValue(forKey: id)
            threads.removeValue(forKey: id)
            memories.removeValue(forKey: id)
            reactions.removeValue(forKey: id)
        }
    }
}

extension InMemoryMessagingGateway {
    func injectSaveError(_ e: MessagingGatewayError) { saveError = e }
    func injectFetchAssetError(_ e: MessagingGatewayError) { fetchAssetError = e }
}
