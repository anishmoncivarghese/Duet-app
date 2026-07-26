// Duet/Duet/Duet/Features/PeriodTracker/Models/CycleSettings.swift
import Foundation
import SwiftData

@Model final class CycleSettings {
    var id: UUID = UUID()
    var ownerUserID: String = ""
    var tracksOwnCycle: Bool = false
    var setupCompleted: Bool = false
    var averageCycleLength: Int = 28
    var averagePeriodLength: Int = 5
    var ttcModeEnabled: Bool = false
    var shareWithPartner: Bool = true        // false = Private Mode
    var showOnSharedCalendar: Bool = false
    var partnerCareCardsEnabled: Bool = true
    var partnerNotifyPeriodStart: Bool = true
    var partnerNotifyFertileWindow: Bool = false
    var createdAt: Date = Date()

    init() {}
}
