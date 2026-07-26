// Duet/Duet/Duet/Features/PeriodTracker/Services/CycleGateway.swift
import Foundation

enum CycleCoordinatorError: Error, Equatable {
    case encryptionFailed
    case decryptionFailed
}

struct CycleEventEnvelope: Equatable, Sendable {
    let id: UUID
    let ownerUserID: String
    let eventDate: Date
    let typeRaw: String
    let createdAt: Date
    let payloadCiphertext: Data
    let payloadNonce: Data
}

struct CycleSettingsEnvelope: Equatable, Sendable {
    let id: UUID
    let ownerUserID: String
    let tracksOwnCycle: Bool
    let setupCompleted: Bool
    let averageCycleLength: Int
    let averagePeriodLength: Int
    let ttcModeEnabled: Bool
    let shareWithPartner: Bool
    let showOnSharedCalendar: Bool
    let partnerCareCardsEnabled: Bool
    let partnerNotifyPeriodStart: Bool
    let partnerNotifyFertileWindow: Bool
    let createdAt: Date
}

struct CycleChangesResult: Sendable {
    let upsertedEvents: [CycleEventEnvelope]
    let upsertedSettings: [CycleSettingsEnvelope]
    let deletedIDs: [UUID]
    let newToken: Data?
}

protocol CycleGateway: Sendable {
    func saveEvent(_ env: CycleEventEnvelope) async throws
    func saveSettings(_ env: CycleSettingsEnvelope) async throws
    func deleteEvent(id: UUID) async throws
    func fetchChanges(since: Data?) async throws -> CycleChangesResult
    func ensureSubscription() async throws
}
