// Duet/Duet/Features/Rules/Services/RulesGateway.swift
import CloudKit
import Foundation

// MARK: — Envelope types

struct RuleEnvelope: Equatable, Sendable {
    let id: UUID
    let tagRaw: String
    let createdAt: Date
    let createdByUserRecordName: String
    let deletedAt: Date?
}

struct RuleVersionEnvelope: Equatable, Sendable {
    let id: UUID
    let ruleID: UUID
    let ruleTagRaw: String
    let stateRaw: String
    let ciphertext: Data
    let nonce: Data
    let rejectionReasonCiphertext: Data?
    let rejectionReasonNonce: Data?
    let proposedAt: Date
    let proposedByUserRecordName: String
    let proposedByDisplayName: String
    let decidedAt: Date?
    let decidedByUserRecordName: String?
    let decidedByDisplayName: String?
    let counteredByVersionID: UUID?
    let supersededByVersionID: UUID?
    let isDeletionRequest: Bool
    let etag: String?   // CKRecord.recordChangeTag for optimistic concurrency
}

struct RulesZoneChanges: Equatable, Sendable {
    let rules: [RuleEnvelope]
    let versions: [RuleVersionEnvelope]
    let newToken: Data?
}

// MARK: — Errors

enum RulesGatewayError: Error, Equatable, Sendable {
    case serverRecordChanged(latestVersion: RuleVersionEnvelope?)
    case wrapped(code: CKError.Code, description: String)
}

// MARK: — Protocol

protocol RulesGateway: Sendable {
    func saveRule(_ env: RuleEnvelope) async throws
    /// Saves a single version. Uses .ifServerRecordUnchanged via etag for race safety.
    /// Throws RulesGatewayError.serverRecordChanged if the server record changed since etag was read.
    func saveVersion(_ env: RuleVersionEnvelope) async throws
    /// Saves multiple versions atomically (e.g. counter-propose: mark old .countered + create new .proposed).
    func saveVersionsAtomically(_ envs: [RuleVersionEnvelope]) async throws
    /// Hard-deletes a Rule record. SwiftData cascade removes versions + thread locally.
    func deleteRule(id: UUID) async throws
    func fetchChanges(since: Data?) async throws -> RulesZoneChanges
    /// Direct fetch of a single version record by ID — bypasses zone-change tokens.
    /// Used to poll the current state of a pending version without relying on change tracking.
    func fetchVersion(id: UUID) async throws -> RuleVersionEnvelope?
    /// Idempotent — creates CKQuerySubscription on CD_RuleVersion if not already present.
    func ensureVersionSubscription() async throws
}
