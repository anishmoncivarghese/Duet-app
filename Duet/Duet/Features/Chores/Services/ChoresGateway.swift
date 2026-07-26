// Duet/Duet/Features/Chores/Services/ChoresGateway.swift
import Foundation

// MARK: — Envelope types

struct ChoreEnvelope: Equatable, Sendable {
    let id: UUID
    let title: String
    let cadenceRaw: String
    let difficultyRaw: String
    let timeOfDayRaw: String
    let assignedToPartnerA: Bool
    let altStartsWithPartnerA: Bool
    let altReferenceDate: Date
    let weekday: Int
    let monthDay: Int
    let reminderMinutesSinceMidnight: Int
    let createdAt: Date
    let isActive: Bool
}

/// Identifies a chore instance by (choreId, dueDate) — no standalone UUID.
/// Both phones generate instances independently; the stable key lets them
/// reference the same CloudKit record when syncing completion status.
struct ChoreInstanceEnvelope: Equatable, Sendable {
    let choreId: UUID
    let dueDate: Date           // UTC midnight
    let choreTitle: String
    let difficultyRaw: String
    let timeOfDayRaw: String
    let assignedToPartnerA: Bool
    let completedAt: Date?
    let completedByPartnerA: Bool?
    let pointsAwarded: Int
    let lastNudgedAt: Date?
}

struct PointsEntryEnvelope: Equatable, Sendable {
    let id: UUID
    let earnedByPartnerA: Bool
    let points: Int
    let choreTitle: String
    let choreInstanceId: UUID?
    let isBonus: Bool
    let earnedAt: Date
    let monthKey: String
}

struct NudgeEventEnvelope: Equatable, Sendable {
    let id: UUID
    let choreInstanceId: UUID
    let choreTitle: String
    let sentByPartnerA: Bool
    let sentAt: Date
    let isCompletion: Bool
}

struct ChoresZoneChanges: Equatable, Sendable {
    let chores: [ChoreEnvelope]
    let instances: [ChoreInstanceEnvelope]
    let pointsEntries: [PointsEntryEnvelope]
    let nudgeEvents: [NudgeEventEnvelope]
    let newToken: Data?
}

// MARK: — Protocol

protocol ChoresGateway: Sendable {
    func saveChore(_ env: ChoreEnvelope) async throws
    func saveChoreInstance(_ env: ChoreInstanceEnvelope) async throws
    func savePointsEntry(_ env: PointsEntryEnvelope) async throws
    func saveNudgeEvent(_ env: NudgeEventEnvelope) async throws
    func fetchChanges(since: Data?) async throws -> ChoresZoneChanges
    func ensureSubscription() async throws
}
