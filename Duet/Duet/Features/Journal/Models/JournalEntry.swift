// Duet/Duet/Duet/Features/Journal/Models/JournalEntry.swift
import Foundation
import SwiftData

@Model final class JournalEntry {
    var id: UUID = UUID()
    var authorUserID: String = ""
    var authorName: String = ""
    var entryDate: Date = Date()
    var createdAt: Date = Date()
    var lastEditedAt: Date = Date()
    var lastAppendedAt: Date = Date()
    var moodRaw: String = ""
    var bodyCiphertext: Data = Data()
    var bodyNonce: Data = Data()

    init() {}

    var isEditable: Bool { Calendar.current.isDateInToday(createdAt) }
    var isRetroactive: Bool { !Calendar.current.isDate(createdAt, inSameDayAs: entryDate) }
    var mood: Mood? { Mood(rawValue: moodRaw) }
}

enum Mood: String, CaseIterable {
    case happy   = "happy"
    case neutral = "neutral"
    case sad     = "sad"
    case angry   = "angry"
    case tired   = "tired"

    var emoji: String {
        switch self {
        case .happy:   return "😊"
        case .neutral: return "😐"
        case .sad:     return "😢"
        case .angry:   return "😤"
        case .tired:   return "😴"
        }
    }
}
