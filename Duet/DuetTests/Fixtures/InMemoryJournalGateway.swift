// Duet/Duet/DuetTests/Fixtures/InMemoryJournalGateway.swift
@testable import Duet
import Foundation

actor InMemoryJournalGateway: JournalGateway {
    private(set) var entries: [UUID: JournalEntryEnvelope] = [:]
    private(set) var deletedIDs: [UUID] = []
    private(set) var subscriptionEnsured = false

    var saveError: Error?
    var fetchChangesError: Error?

    func saveEntry(_ env: JournalEntryEnvelope) async throws {
        if let e = saveError { saveError = nil; throw e }
        entries[env.id] = env
    }

    func deleteEntry(id: UUID) async throws {
        entries.removeValue(forKey: id)
        deletedIDs.append(id)
    }

    func fetchChanges(since: Data?) async throws -> JournalChangesResult {
        if let e = fetchChangesError { fetchChangesError = nil; throw e }
        return JournalChangesResult(upserted: Array(entries.values), deletedIDs: deletedIDs, newToken: nil)
    }

    func ensureSubscription() async throws {
        subscriptionEnsured = true
    }

    func seed(_ env: JournalEntryEnvelope) { entries[env.id] = env }
}
