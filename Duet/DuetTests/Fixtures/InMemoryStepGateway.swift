// Duet/Duet/DuetTests/Fixtures/InMemoryStepGateway.swift
@testable import Duet
import Foundation

actor InMemoryStepGateway: StepGateway {
    private(set) var entries: [UUID: StepEntryEnvelope] = [:]
    private(set) var deletedIDs: [UUID] = []
    private(set) var subscriptionEnsured = false

    var saveError: Error?
    var fetchChangesError: Error?

    func saveEntry(_ env: StepEntryEnvelope) async throws {
        if let e = saveError { saveError = nil; throw e }
        entries[env.id] = env
    }

    func fetchChanges(since: Data?) async throws -> StepChangesResult {
        if let e = fetchChangesError { fetchChangesError = nil; throw e }
        return StepChangesResult(
            upserted: Array(entries.values),
            deletedIDs: deletedIDs,
            newToken: nil
        )
    }

    func ensureSubscription() async throws {
        subscriptionEnsured = true
    }

    func seed(_ env: StepEntryEnvelope) { entries[env.id] = env }
    func savedEntry(for id: UUID) -> StepEntryEnvelope? { entries[id] }
}
