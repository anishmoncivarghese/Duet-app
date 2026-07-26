// Duet/Duet/Duet/Features/PeriodTracker/Services/CyclePredictionEngine.swift
import Foundation

enum PredictionConfidence: String, Sendable {
    case low    // < 1 confirmed cycle
    case medium // 1–2 cycles
    case high   // 3+ cycles
}

enum CyclePhase: String, Sendable {
    case menstrual
    case follicular
    case ovulatory
    case luteal

    var emoji: String {
        switch self {
        case .menstrual:  return "🔴"
        case .follicular: return "🌿"
        case .ovulatory:  return "✨"
        case .luteal:     return "🌙"
        }
    }

    var displayName: String {
        switch self {
        case .menstrual:  return "Menstrual"
        case .follicular: return "Follicular"
        case .ovulatory:  return "Ovulatory"
        case .luteal:     return "Luteal"
        }
    }

    var partnerCopy: String {
        switch self {
        case .menstrual:  return "Her period started. Be gentle and present."
        case .follicular: return "Energy and mood tend to rise. Good week for shared plans."
        case .ovulatory:  return "Peak energy and confidence. She'll likely feel great."
        case .luteal:     return "May feel more tired. Small acts of care go a long way."
        }
    }
}

struct CyclePredictions: Equatable, Sendable {
    let lastPeriodStart: Date?
    let averageCycleLength: Int
    let averagePeriodLength: Int
    let predictedNextPeriod: Date?
    let predictedOvulation: Date?
    let fertileWindowStart: Date?   // ovulation - 5
    let fertileWindowEnd: Date?     // ovulation + 1
    let pmsWindowStart: Date?       // nextPeriod - 5
    let pmsWindowEnd: Date?         // nextPeriod - 1
    let confidence: PredictionConfidence
    let confirmedCycleCount: Int
}

enum CyclePredictionEngine {

    private static var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone.current
        return c
    }

    /// Sorted `.periodStart` dates (startOfDay) for the given owner, ascending.
    private static func periodStarts(in events: [CycleEvent], ownerID: String) -> [Date] {
        events
            .filter { $0.ownerUserID == ownerID && $0.typeRaw == CycleEventType.periodStart.rawValue }
            .map { cal.startOfDay(for: $0.eventDate) }
            .sorted()
    }

    static func predictions(events: [CycleEvent], settings: CycleSettings) -> CyclePredictions {
        let starts = periodStarts(in: events, ownerID: settings.ownerUserID)
        let confirmedCycles = max(0, starts.count - 1)

        let gaps: [Int] = zip(starts, starts.dropFirst()).map {
            cal.dateComponents([.day], from: $0, to: $1).day ?? 0
        }
        let lastGaps = Array(gaps.suffix(3))
        let avgCycle: Int = lastGaps.isEmpty
            ? settings.averageCycleLength
            : Int((Double(lastGaps.reduce(0, +)) / Double(lastGaps.count)).rounded())

        let confidence: PredictionConfidence = {
            switch confirmedCycles {
            case 0:    return .low
            case 1, 2: return .medium
            default:   return .high
            }
        }()

        guard let last = starts.last else {
            return CyclePredictions(
                lastPeriodStart: nil,
                averageCycleLength: avgCycle,
                averagePeriodLength: settings.averagePeriodLength,
                predictedNextPeriod: nil,
                predictedOvulation: nil,
                fertileWindowStart: nil, fertileWindowEnd: nil,
                pmsWindowStart: nil, pmsWindowEnd: nil,
                confidence: .low,
                confirmedCycleCount: 0
            )
        }

        let nextPeriod   = cal.date(byAdding: .day, value: avgCycle, to: last)
        let ovulation    = nextPeriod.flatMap { cal.date(byAdding: .day, value: -14, to: $0) }
        let fertileStart = ovulation.flatMap { cal.date(byAdding: .day, value: -5, to: $0) }
        let fertileEnd   = ovulation.flatMap { cal.date(byAdding: .day, value: 1, to: $0) }
        let pmsStart     = nextPeriod.flatMap { cal.date(byAdding: .day, value: -5, to: $0) }
        let pmsEnd       = nextPeriod.flatMap { cal.date(byAdding: .day, value: -1, to: $0) }

        return CyclePredictions(
            lastPeriodStart: last,
            averageCycleLength: avgCycle,
            averagePeriodLength: settings.averagePeriodLength,
            predictedNextPeriod: nextPeriod,
            predictedOvulation: ovulation,
            fertileWindowStart: fertileStart, fertileWindowEnd: fertileEnd,
            pmsWindowStart: pmsStart, pmsWindowEnd: pmsEnd,
            confidence: confidence,
            confirmedCycleCount: confirmedCycles
        )
    }

    static func currentPhase(events: [CycleEvent], settings: CycleSettings, today: Date) -> CyclePhase {
        let day = cal.startOfDay(for: today)
        let p = predictions(events: events, settings: settings)
        let starts = periodStarts(in: events, ownerID: settings.ownerUserID)

        if let lastStart = starts.last(where: { $0 <= day }) {
            let periodEndDay = cal.date(byAdding: .day, value: p.averagePeriodLength - 1, to: lastStart) ?? lastStart
            if day >= lastStart && day <= periodEndDay { return .menstrual }
        }

        if let ov = p.predictedOvulation,
           let lo = cal.date(byAdding: .day, value: -1, to: ov),
           let hi = cal.date(byAdding: .day, value: 1, to: ov) {
            if day >= lo && day <= hi { return .ovulatory }
        }

        if let ov = p.predictedOvulation, let next = p.predictedNextPeriod,
           day > ov && day < next {
            return .luteal
        }

        return .follicular
    }
}
