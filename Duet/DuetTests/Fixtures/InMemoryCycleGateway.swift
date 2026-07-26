// Duet/Duet/DuetTests/Fixtures/InMemoryCycleGateway.swift
@testable import Duet
import Foundation

actor InMemoryCycleGateway: CycleGateway {
    private(set) var events: [UUID: CycleEventEnvelope] = [:]
    private(set) var settings: [UUID: CycleSettingsEnvelope] = [:]
    private(set) var deletedIDs: [UUID] = []
    private(set) var subscriptionEnsured = false

    var saveError: Error?
    var fetchChangesError: Error?

    func saveEvent(_ env: CycleEventEnvelope) async throws {
        if let e = saveError { saveError = nil; throw e }
        events[env.id] = env
    }

    func saveSettings(_ env: CycleSettingsEnvelope) async throws {
        if let e = saveError { saveError = nil; throw e }
        settings[env.id] = env
    }

    func deleteEvent(id: UUID) async throws {
        events.removeValue(forKey: id)
        deletedIDs.append(id)
    }

    func fetchChanges(since: Data?) async throws -> CycleChangesResult {
        if let e = fetchChangesError { fetchChangesError = nil; throw e }
        return CycleChangesResult(
            upsertedEvents: Array(events.values),
            upsertedSettings: Array(settings.values),
            deletedIDs: deletedIDs,
            newToken: nil
        )
    }

    func ensureSubscription() async throws {
        subscriptionEnsured = true
    }

    func seedEvent(_ env: CycleEventEnvelope) { events[env.id] = env }
    func seedSettings(_ env: CycleSettingsEnvelope) { settings[env.id] = env }
}
