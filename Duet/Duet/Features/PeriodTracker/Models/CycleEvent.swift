// Duet/Duet/Duet/Features/PeriodTracker/Models/CycleEvent.swift
import Foundation
import SwiftData

@Model final class CycleEvent {
    var id: UUID = UUID()
    var ownerUserID: String = ""        // routing — plaintext
    var eventDate: Date = Date()         // calendar date (startOfDay) — plaintext
    var typeRaw: String = ""             // CycleEventType raw value — plaintext
    var createdAt: Date = Date()         // plaintext
    var payloadCiphertext: Data = Data() // encrypted CycleEventPayload (JSON)
    var payloadNonce: Data = Data()

    init() {}

    var type: CycleEventType? { CycleEventType(rawValue: typeRaw) }
}

enum CycleEventType: String, CaseIterable, Sendable {
    case periodStart = "periodStart"
    case periodEnd   = "periodEnd"
    case dailyLog    = "dailyLog"
}

/// In-memory only. JSON-encoded then sealed via `MessageCryptoSession`. Never stored raw.
struct CycleEventPayload: Codable, Equatable, Sendable {
    var flowRaw: String = ""        // FlowIntensity raw or ""
    var moodRaw: String = ""        // CycleMood raw or ""
    var symptomsJSON: String = ""   // comma-joined CycleSymptom raws or ""
    var opkResultRaw: String = ""   // OPKResult raw or ""
    var intimacyLogged: Bool = false
    var notes: String = ""

    init(
        flowRaw: String = "",
        moodRaw: String = "",
        symptomsJSON: String = "",
        opkResultRaw: String = "",
        intimacyLogged: Bool = false,
        notes: String = ""
    ) {
        self.flowRaw = flowRaw
        self.moodRaw = moodRaw
        self.symptomsJSON = symptomsJSON
        self.opkResultRaw = opkResultRaw
        self.intimacyLogged = intimacyLogged
        self.notes = notes
    }

    var flow: FlowIntensity? { FlowIntensity(rawValue: flowRaw) }
    var mood: CycleMood? { CycleMood(rawValue: moodRaw) }
    var opkResult: OPKResult? { OPKResult(rawValue: opkResultRaw) }
    var symptoms: [CycleSymptom] {
        symptomsJSON.split(separator: ",").compactMap { CycleSymptom(rawValue: String($0)) }
    }

    static func symptomsJSON(from symptoms: [CycleSymptom]) -> String {
        symptoms.map(\.rawValue).joined(separator: ",")
    }
}

enum FlowIntensity: String, CaseIterable, Sendable {
    case spotting = "spotting"
    case light    = "light"
    case medium   = "medium"
    case heavy    = "heavy"

    var label: String {
        switch self {
        case .spotting: return "Spotting"
        case .light:    return "Light"
        case .medium:   return "Medium"
        case .heavy:    return "Heavy"
        }
    }
}

enum CycleMood: String, CaseIterable, Sendable {
    case great     = "great"
    case good      = "good"
    case neutral   = "neutral"
    case low       = "low"
    case difficult = "difficult"

    var emoji: String {
        switch self {
        case .great:     return "😄"
        case .good:      return "🙂"
        case .neutral:   return "😐"
        case .low:       return "😔"
        case .difficult: return "😣"
        }
    }
}

enum CycleSymptom: String, CaseIterable, Sendable {
    case cramps        = "cramps"
    case headache      = "headache"
    case bloating      = "bloating"
    case fatigue       = "fatigue"
    case acne          = "acne"
    case tenderBreasts = "tenderBreasts"
    case backPain      = "backPain"
    case nausea        = "nausea"
    case moodSwings    = "moodSwings"
    case insomnia      = "insomnia"

    var label: String {
        switch self {
        case .cramps:        return "Cramps"
        case .headache:      return "Headache"
        case .bloating:      return "Bloating"
        case .fatigue:       return "Fatigue"
        case .acne:          return "Acne"
        case .tenderBreasts: return "Tender breasts"
        case .backPain:      return "Back pain"
        case .nausea:        return "Nausea"
        case .moodSwings:    return "Mood swings"
        case .insomnia:      return "Insomnia"
        }
    }
}

enum OPKResult: String, CaseIterable, Sendable {
    case negative = "negative"
    case positive = "positive"
    case peak     = "peak"

    var label: String {
        switch self {
        case .negative: return "Negative"
        case .positive: return "Positive"
        case .peak:     return "Peak"
        }
    }
}
