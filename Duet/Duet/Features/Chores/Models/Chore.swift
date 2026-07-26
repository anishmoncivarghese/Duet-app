// Duet/Duet/Features/Chores/Models/Chore.swift
import Foundation
import SwiftData

@Model final class Chore {
    var id: UUID = UUID()
    var title: String = ""
    var cadenceRaw: String = ChoreCadence.daily.rawValue
    var difficultyRaw: String = ChoreDifficulty.medium.rawValue
    var timeOfDayRaw: String = ChoreTimeOfDay.anytime.rawValue
    var assignedToPartnerA: Bool = true
    var altStartsWithPartnerA: Bool = true
    var altReferenceDate: Date = Date()
    var weekday: Int = 1          // Calendar.weekday value; inferred from createdAt
    var monthDay: Int = 1         // 1–31; inferred from createdAt
    var reminderMinutesSinceMidnight: Int = -1   // -1 = no reminder; 0–1439
    var createdAt: Date = Date()
    var isActive: Bool = true

    var cadence: ChoreCadence { ChoreCadence(rawValue: cadenceRaw) ?? .daily }
    var difficulty: ChoreDifficulty { ChoreDifficulty(rawValue: difficultyRaw) ?? .medium }
    var timeOfDay: ChoreTimeOfDay { ChoreTimeOfDay(rawValue: timeOfDayRaw) ?? .anytime }

    init(
        id: UUID = UUID(),
        title: String = "",
        cadence: ChoreCadence = .daily,
        difficulty: ChoreDifficulty = .medium,
        timeOfDay: ChoreTimeOfDay = .anytime,
        assignedToPartnerA: Bool = true,
        altStartsWithPartnerA: Bool = true,
        altReferenceDate: Date = Date(),
        weekday: Int = 1,
        monthDay: Int = 1,
        reminderMinutesSinceMidnight: Int = -1,
        createdAt: Date = Date(),
        isActive: Bool = true
    ) {
        self.id = id
        self.title = title
        self.cadenceRaw = cadence.rawValue
        self.difficultyRaw = difficulty.rawValue
        self.timeOfDayRaw = timeOfDay.rawValue
        self.assignedToPartnerA = assignedToPartnerA
        self.altStartsWithPartnerA = altStartsWithPartnerA
        self.altReferenceDate = altReferenceDate
        self.weekday = weekday
        self.monthDay = monthDay
        self.reminderMinutesSinceMidnight = reminderMinutesSinceMidnight
        self.createdAt = createdAt
        self.isActive = isActive
    }
}
