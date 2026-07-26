// Duet/Duet/Features/Messaging/Services/MessagingGateway.swift
import CloudKit
import Foundation

struct MessageEnvelope: Equatable, Sendable {
    let id: UUID
    let threadID: UUID
    let senderUserRecordName: String
    let senderDisplayName: String
    let threadDisplayName: String
    let sentAt: Date
    let contentKindRaw: String
    let ciphertext: Data
    let nonce: Data
    let assetRef: String?
    let assetSize: Int?
}

struct ThreadEnvelope: Equatable, Sendable {
    let id: UUID
    let parentKindRaw: String
    let parentID: UUID?
    let createdAt: Date
    let lastActivity: Date
}

struct MemoryEnvelope: Equatable, Sendable {
    let id: UUID
    let title: String
    let emoji: String
    let createdAt: Date
    let createdByUserRecordName: String
    let threadID: UUID
}

struct ReactionEnvelope: Equatable, Sendable {
    let id: UUID
    let messageID: UUID
    let senderUserRecordName: String
    let emoji: String
    let sentAt: Date
}

struct ZoneChanges: Equatable, Sendable {
    let messages: [MessageEnvelope]
    let threads: [ThreadEnvelope]
    let memories: [MemoryEnvelope]
    let reactions: [ReactionEnvelope]
    /// Record names (UUID strings) deleted on the server since the last token —
    /// drives cross-device thread/message deletion. Empty for non-delete syncs.
    let deletedRecordNames: [String]
    let newToken: Data?       // CKServerChangeToken serialized

    init(
        messages: [MessageEnvelope],
        threads: [ThreadEnvelope],
        memories: [MemoryEnvelope],
        reactions: [ReactionEnvelope],
        deletedRecordNames: [String] = [],
        newToken: Data?
    ) {
        self.messages = messages
        self.threads = threads
        self.memories = memories
        self.reactions = reactions
        self.deletedRecordNames = deletedRecordNames
        self.newToken = newToken
    }
}

enum MessagingGatewayError: Error, Equatable, Sendable {
    case assetNotFound
    case wrapped(code: CKError.Code, description: String)
}

protocol MessagingGateway: Sendable {
    func saveMessage(_ envelope: MessageEnvelope) async throws
    func saveThread(_ envelope: ThreadEnvelope) async throws
    func saveMemory(_ envelope: MemoryEnvelope) async throws
    func saveReaction(_ envelope: ReactionEnvelope) async throws

    /// Uploads encrypted asset bytes to a `CD_EncryptedAsset` record. Returns the record ID
    /// to store on Message.assetRef.
    func saveEncryptedAsset(localFileURL: URL) async throws -> String

    /// Downloads the asset for the given record ID to a local URL inside `Caches/MessagingAssets/`.
    func fetchEncryptedAsset(recordID: String) async throws -> URL

    /// Pulls all changes since `since`. Returns envelopes + new opaque token.
    func fetchChanges(since: Data?) async throws -> ZoneChanges

    /// Idempotent: ensures a CKQuerySubscription on CD_Message exists with the right desiredKeys + NSE category.
    func ensureMessageSubscription() async throws

    /// Deletes a reaction record from CloudKit. No-ops if the record no longer exists.
    func deleteReaction(id: UUID) async throws

    /// Deletes a batch of records (thread + its messages/reactions/memory/assets) by
    /// record name. Best-effort: already-missing records are treated as success.
    func deleteThreadRecords(recordNames: [String]) async throws
}
