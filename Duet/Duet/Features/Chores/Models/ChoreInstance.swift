// Duet/Duet/Features/Chores/Models/ChoreInstance.swift
import Foundation
import SwiftData

@Model final class ChoreInstance {
    var id: UUID = UUID()
    var choreId: UUID = UUID()
    var choreTitle: String = ""
    var difficultyRaw: String = ChoreDifficulty.medium.rawValue
    var timeOfDayRaw: String = ChoreTimeOfDay.anytime.rawValue   // denormalized from parent Chore for grouping
    var dueDate: Date = Date()
    var assignedToPartnerA: Bool = true
    var completedAt: Date? = nil
    var completedByPartnerA: Bool? = nil
    var pointsAwarded: Int = 0
    var proofPhotoData: Data? = nil
    var lastNudgedAt: Date? = nil

    var difficulty: ChoreDifficulty { ChoreDifficulty(rawValue: difficultyRaw) ?? .medium }
    var timeOfDay: ChoreTimeOfDay { ChoreTimeOfDay(rawValue: timeOfDayRaw) ?? .anytime }
    var isCompleted: Bool { completedAt != nil }

    // Derived — never stored — to prevent UI from lying about who claimed
    var isClaimedByOther: Bool {
        guard let done = completedByPartnerA else { return false }
        return done != assignedToPartnerA
    }

    init(
        id: UUID = UUID(),
        choreId: UUID = UUID(),
        choreTitle: String = "",
        difficulty: ChoreDifficulty = .medium,
        timeOfDay: ChoreTimeOfDay = .anytime,
        dueDate: Date = Date(),
        assignedToPartnerA: Bool = true,
        completedAt: Date? = nil,
        completedByPartnerA: Bool? = nil,
        pointsAwarded: Int = 0,
        proofPhotoData: Data? = nil,
        lastNudgedAt: Date? = nil
    ) {
        self.id = id
        self.choreId = choreId
        self.choreTitle = choreTitle
        self.difficultyRaw = difficulty.rawValue
        self.timeOfDayRaw = timeOfDay.rawValue
        self.dueDate = dueDate
        self.assignedToPartnerA = assignedToPartnerA
        self.completedAt = completedAt
        self.completedByPartnerA = completedByPartnerA
        self.pointsAwarded = pointsAwarded
        self.proofPhotoData = proofPhotoData
        self.lastNudgedAt = lastNudgedAt
    }
}
