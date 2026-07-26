// Duet/Duet/Duet/Features/Health/Services/StepGateway.swift
import Foundation

struct StepEntryEnvelope: Equatable, Sendable {
    let id: UUID
    let ownerUserID: String
    let date: Date          // stored as startOfDay
    let stepCount: Int
    let stepGoal: Int
    let pointsAwarded: Bool
    let updatedAt: Date
    let createdAt: Date
}

struct StepChangesResult: Sendable {
    let upserted: [StepEntryEnvelope]   // ALL ownerUserIDs — both partners
    let deletedIDs: [UUID]
    let newToken: Data?
}

protocol StepGateway: Sendable {
    func saveEntry(_ env: StepEntryEnvelope) async throws
    func fetchChanges(since: Data?) async throws -> StepChangesResult
    func ensureSubscription() async throws
}
