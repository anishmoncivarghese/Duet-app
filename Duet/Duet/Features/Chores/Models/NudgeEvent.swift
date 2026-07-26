// Duet/Duet/Features/Chores/Models/NudgeEvent.swift
import Foundation
import SwiftData

@Model final class NudgeEvent {
    var id: UUID = UUID()
    var choreInstanceId: UUID = UUID()
    var choreTitle: String = ""
    var sentByPartnerA: Bool = true
    var sentAt: Date = Date()
    var consumed: Bool = false
    var isCompletion: Bool = false   // true = partner finished task; false = nudge reminder

    init(
        id: UUID = UUID(),
        choreInstanceId: UUID = UUID(),
        choreTitle: String = "",
        sentByPartnerA: Bool = true,
        sentAt: Date = Date(),
        consumed: Bool = false,
        isCompletion: Bool = false
    ) {
        self.id = id
        self.choreInstanceId = choreInstanceId
        self.choreTitle = choreTitle
        self.sentByPartnerA = sentByPartnerA
        self.sentAt = sentAt
        self.consumed = consumed
        self.isCompletion = isCompletion
    }
}
