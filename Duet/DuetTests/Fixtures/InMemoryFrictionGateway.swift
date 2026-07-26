// Duet/Duet/DuetTests/Fixtures/InMemoryFrictionGateway.swift
@testable import Duet
import Foundation

actor InMemoryFrictionGateway: FrictionGateway {
    private(set) var conflicts: [UUID: ConflictEnvelope] = [:]
    private(set) var deletedIDs: [UUID] = []
    private(set) var subscriptionEnsured = false
    private(set) var lastResolvingFlag = false

    var saveError: Error?
    var fetchChangesError: Error?

    func saveConflict(_ env: ConflictEnvelope, myUserID: String, resolving: Bool) async throws {
        if let e = saveError { saveError = nil; throw e }
        lastResolvingFlag = resolving
        conflicts[env.id] = env
    }
    func deleteConflict(id: UUID) async throws {
        conflicts.removeValue(forKey: id)
        deletedIDs.append(id)
    }
    func fetchChanges(since: Data?) async throws -> ConflictChangesResult {
        if let e = fetchChangesError { fetchChangesError = nil; throw e }
        return ConflictChangesResult(upserted: Array(conflicts.values), deletedIDs: deletedIDs, newToken: nil)
    }
    func ensureSubscription() async throws { subscriptionEnsured = true }
    func seed(_ env: ConflictEnvelope) { conflicts[env.id] = env }
}
