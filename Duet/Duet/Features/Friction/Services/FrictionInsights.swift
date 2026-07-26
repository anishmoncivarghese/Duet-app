// Duet/Duet/Duet/Features/Friction/Services/FrictionInsights.swift
import Foundation

struct FrictionInsightsData: Equatable, Sendable {
    var byTopic: [ConflictTopic: Int]
    var bySeverity: [ConflictSeverity: Int]
    var byTrigger: [ConflictTrigger: Int]
    var byMood: [ConflictMood: Int]
    var total: Int
    var openCount: Int

    static let empty = FrictionInsightsData(byTopic: [:], bySeverity: [:], byTrigger: [:], byMood: [:], total: 0, openCount: 0)
}

enum FrictionInsights {
    static func compute(from conflicts: [ConflictEnvelope]) -> FrictionInsightsData {
        var byTopic: [ConflictTopic: Int] = [:]
        var bySeverity: [ConflictSeverity: Int] = [:]
        var byTrigger: [ConflictTrigger: Int] = [:]
        var byMood: [ConflictMood: Int] = [:]
        var openCount = 0
        for c in conflicts {
            if let t = ConflictTopic(rawValue: c.topicRaw) { byTopic[t, default: 0] += 1 }
            if let s = ConflictSeverity(rawValue: c.severityRaw) { bySeverity[s, default: 0] += 1 }
            if let raw = c.triggerRaw, let tr = ConflictTrigger(rawValue: raw) { byTrigger[tr, default: 0] += 1 }
            if let raw = c.p1MoodRaw, let m = ConflictMood(rawValue: raw) { byMood[m, default: 0] += 1 }
            if let raw = c.p2MoodRaw, let m = ConflictMood(rawValue: raw) { byMood[m, default: 0] += 1 }
            if ConflictStatus(rawValue: c.statusRaw) == .open { openCount += 1 }
        }
        return FrictionInsightsData(byTopic: byTopic, bySeverity: bySeverity, byTrigger: byTrigger,
                                    byMood: byMood, total: conflicts.count, openCount: openCount)
    }
}
