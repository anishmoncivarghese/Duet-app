// Duet/Duet/Duet/Features/Friction/Services/FrictionGateway.swift
import Foundation

struct ConflictEnvelope: Equatable, Sendable {
    let id: UUID
    let createdAt: Date
    let occurredOn: Date
    let title: String
    let topicRaw: String
    let severityRaw: String
    let triggerRaw: String?
    let statusRaw: String
    let resolvedAt: Date?
    let resolvedByID: String?
    let p1AuthorID: String
    let p1Text: String
    let p1MoodRaw: String?
    let p2AuthorID: String?
    let p2Text: String?
    let p2MoodRaw: String?
}

struct ConflictChangesResult: Sendable {
    let upserted: [ConflictEnvelope]
    let deletedIDs: [UUID]
    let newToken: Data?
}

protocol FrictionGateway: Sendable {
    /// Saves a conflict. `myUserID` lets the live gateway re-apply only the
    /// fields this device owns (its perspective slot) on a `serverRecordChanged`
    /// merge. `resolving` additionally re-applies status/resolved fields.
    func saveConflict(_ env: ConflictEnvelope, myUserID: String, resolving: Bool) async throws
    func deleteConflict(id: UUID) async throws
    func fetchChanges(since: Data?) async throws -> ConflictChangesResult
    func ensureSubscription() async throws
}
