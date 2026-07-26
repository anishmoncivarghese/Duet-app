// Duet/Duet/Duet/Features/Health/Models/StepEntry.swift
import Foundation
import SwiftData

@Model
final class StepEntry {
    var id: UUID = UUID()
    /// Routing key, plaintext. The owning partner's user record name.
    var ownerUserID: String = ""
    /// Normalized to Calendar.current.startOfDay — upsert key together with ownerUserID.
    var date: Date = Date()
    /// Latest HealthKit reading (0 if none yet).
    var stepCount: Int = 0
    /// Personal daily goal, editable. Default 10,000.
    var stepGoal: Int = 10_000
    /// True once points are awarded for the day; locked regardless of later goal changes.
    var pointsAwarded: Bool = false
    var updatedAt: Date = Date()
    var createdAt: Date = Date()

    init(
        id: UUID = UUID(),
        ownerUserID: String = "",
        date: Date = Date(),
        stepCount: Int = 0,
        stepGoal: Int = 10_000,
        pointsAwarded: Bool = false,
        updatedAt: Date = Date(),
        createdAt: Date = Date()
    ) {
        self.id = id
        self.ownerUserID = ownerUserID
        self.date = date
        self.stepCount = stepCount
        self.stepGoal = stepGoal
        self.pointsAwarded = pointsAwarded
        self.updatedAt = updatedAt
        self.createdAt = createdAt
    }
}
