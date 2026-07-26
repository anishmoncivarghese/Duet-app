// Duet/Duet/Duet/Features/Journal/Services/JournalGateway.swift
import Foundation

enum JournalCoordinatorError: Error, Equatable {
    case encryptionFailed
    case decryptionFailed
}

struct JournalEntryEnvelope: Equatable, Sendable {
    let id: UUID
    let authorUserID: String
    let authorName: String
    let entryDate: Date
    let createdAt: Date
    let lastEditedAt: Date
    let lastAppendedAt: Date
    let moodRaw: String
    let bodyCiphertext: Data
    let bodyNonce: Data
}

struct JournalChangesResult: Sendable {
    let upserted: [JournalEntryEnvelope]
    let deletedIDs: [UUID]
    let newToken: Data?
}

protocol JournalGateway: Sendable {
    func saveEntry(_ env: JournalEntryEnvelope) async throws
    func deleteEntry(id: UUID) async throws
    func fetchChanges(since: Data?) async throws -> JournalChangesResult
    func ensureSubscription() async throws
}
