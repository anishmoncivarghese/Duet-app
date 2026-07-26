// Duet/Duet/Duet/Features/Friction/Models/Conflict.swift
import Foundation
import SwiftData

@Model final class Conflict {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var occurredOn: Date = Date()
    var title: String = ""
    var topicRaw: String = ConflictTopic.other.rawValue
    var severityRaw: String = ConflictSeverity.fight.rawValue
    var triggerRaw: String?
    var statusRaw: String = ConflictStatus.open.rawValue
    var resolvedAt: Date?
    var resolvedByID: String?

    // Perspective slot 1 — the initiator's side (slot 1 is *defined as* the creator's).
    var p1AuthorID: String = ""
    var p1Text: String = ""
    var p1MoodRaw: String?

    // Perspective slot 2 — the partner's side (nil until they add it).
    var p2AuthorID: String?
    var p2Text: String?
    var p2MoodRaw: String?

    init() {}

    var topic: ConflictTopic { ConflictTopic(rawValue: topicRaw) ?? .other }
    var severity: ConflictSeverity { ConflictSeverity(rawValue: severityRaw) ?? .fight }
    var trigger: ConflictTrigger? { triggerRaw.flatMap(ConflictTrigger.init) }
    var status: ConflictStatus { ConflictStatus(rawValue: statusRaw) ?? .open }
    var isResolved: Bool { status == .resolved }
    var hasPartnerPerspective: Bool { !(p2Text ?? "").isEmpty }
}

enum ConflictTopic: String, CaseIterable, Sendable {
    case money, chores, family, timeTogether, communication, intimacy, other
    var label: String {
        switch self {
        case .money: "Money"; case .chores: "Chores"; case .family: "Family"
        case .timeTogether: "Time together"; case .communication: "Communication"
        case .intimacy: "Intimacy"; case .other: "Other"
        }
    }
    var systemImage: String {
        switch self {
        case .money: "creditcard.fill"; case .chores: "checkmark.circle.fill"
        case .family: "house.fill"; case .timeTogether: "clock.fill"
        case .communication: "bubble.left.and.bubble.right.fill"
        case .intimacy: "heart.fill"; case .other: "ellipsis.circle.fill"
        }
    }
}

enum ConflictSeverity: String, CaseIterable, Sendable {
    case minor, fight, serious
    var label: String {
        switch self { case .minor: "Minor spat"; case .fight: "Real fight"; case .serious: "Serious" }
    }
}

enum ConflictTrigger: String, CaseIterable, Sendable {
    case tired, hungry, stressed, miscommunication, other
    var label: String {
        switch self {
        case .tired: "Tired"; case .hungry: "Hungry"; case .stressed: "Stressed"
        case .miscommunication: "Miscommunication"; case .other: "Other"
        }
    }
}

enum ConflictMood: String, CaseIterable, Sendable {
    case closer, okay, stillHurt
    var label: String {
        switch self { case .closer: "Closer"; case .okay: "Okay"; case .stillHurt: "Still hurt" }
    }
    var emoji: String {
        switch self { case .closer: "💞"; case .okay: "🙂"; case .stillHurt: "💔" }
    }
}

enum ConflictStatus: String, Sendable { case open, resolved }
