// Duet/Duet/DuetTests/Friction/FrictionInsightsTests.swift
@testable import Duet
import Foundation
import Testing

struct FrictionInsightsTests {
    private func env(topic: ConflictTopic, severity: ConflictSeverity, trigger: ConflictTrigger?,
                     status: ConflictStatus = .open, p1Mood: ConflictMood? = nil, p2Mood: ConflictMood? = nil) -> ConflictEnvelope {
        ConflictEnvelope(id: UUID(), createdAt: Date(), occurredOn: Date(), title: "t",
            topicRaw: topic.rawValue, severityRaw: severity.rawValue, triggerRaw: trigger?.rawValue,
            statusRaw: status.rawValue, resolvedAt: nil, resolvedByID: nil,
            p1AuthorID: "A", p1Text: "a", p1MoodRaw: p1Mood?.rawValue,
            p2AuthorID: "B", p2Text: "b", p2MoodRaw: p2Mood?.rawValue)
    }

    @Test func emptyInputProducesZeroes() {
        let d = FrictionInsights.compute(from: [])
        #expect(d.total == 0)
        #expect(d.openCount == 0)
        #expect(d.byTopic.isEmpty)
    }

    @Test func countsByTopic() {
        let d = FrictionInsights.compute(from: [
            env(topic: .money, severity: .fight, trigger: nil),
            env(topic: .money, severity: .minor, trigger: nil),
            env(topic: .chores, severity: .fight, trigger: nil),
        ])
        #expect(d.total == 3)
        #expect(d.byTopic[.money] == 2)
        #expect(d.byTopic[.chores] == 1)
    }

    @Test func countsBySeverityAndTrigger() {
        let d = FrictionInsights.compute(from: [
            env(topic: .money, severity: .serious, trigger: .tired),
            env(topic: .chores, severity: .serious, trigger: .hungry),
            env(topic: .family, severity: .minor, trigger: .tired),
        ])
        #expect(d.bySeverity[.serious] == 2)
        #expect(d.bySeverity[.minor] == 1)
        #expect(d.byTrigger[.tired] == 2)
        #expect(d.byTrigger[.hungry] == 1)
    }

    @Test func moodCountsBothPartners() {
        let d = FrictionInsights.compute(from: [
            env(topic: .money, severity: .fight, trigger: nil, status: .resolved, p1Mood: .closer, p2Mood: .okay),
            env(topic: .chores, severity: .fight, trigger: nil, status: .resolved, p1Mood: .closer, p2Mood: nil),
        ])
        #expect(d.byMood[.closer] == 2)
        #expect(d.byMood[.okay] == 1)
    }

    @Test func openCountTracksStatus() {
        let d = FrictionInsights.compute(from: [
            env(topic: .money, severity: .fight, trigger: nil, status: .open),
            env(topic: .chores, severity: .fight, trigger: nil, status: .resolved),
        ])
        #expect(d.openCount == 1)
        #expect(d.total == 2)
    }
}
