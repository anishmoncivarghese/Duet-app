@testable import Duet
import Foundation

actor InMemoryCalendarGateway: CalendarGateway {
    private(set) var events: [UUID: CalendarEventEnvelope] = [:]
    private(set) var deletedIDs: [UUID] = []
    private(set) var subscriptionEnsured = false

    var saveEventError: Error?
    var fetchChangesError: Error?

    func saveEvent(_ env: CalendarEventEnvelope) async throws {
        if let e = saveEventError { saveEventError = nil; throw e }
        events[env.id] = env
    }

    func deleteEvent(id: UUID) async throws {
        events.removeValue(forKey: id)
        deletedIDs.append(id)
    }

    func fetchChanges(since: Data?) async throws -> CalendarZoneChanges {
        if let e = fetchChangesError { fetchChangesError = nil; throw e }
        return CalendarZoneChanges(
            upserted: Array(events.values),
            deletedIDs: deletedIDs,
            newToken: nil
        )
    }

    func ensureSubscription() async throws {
        subscriptionEnsured = true
    }
}
