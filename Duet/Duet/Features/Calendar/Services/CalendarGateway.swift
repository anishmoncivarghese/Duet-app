import Foundation

// MARK: - Envelope

struct CalendarEventEnvelope: Equatable, Sendable {
    let id: UUID
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let repeatsYearly: Bool
    let location: String
    let note: String
    let addedByUserID: String
    let addedByName: String
    let reminderMinutesBefore: Int
    let createdAt: Date
}

struct CalendarZoneChanges: Equatable, Sendable {
    let upserted: [CalendarEventEnvelope]
    let deletedIDs: [UUID]
    let newToken: Data?
}

// MARK: - Protocol

protocol CalendarGateway: Sendable {
    func saveEvent(_ env: CalendarEventEnvelope) async throws
    func deleteEvent(id: UUID) async throws
    func fetchChanges(since: Data?) async throws -> CalendarZoneChanges
    func ensureSubscription() async throws
}
