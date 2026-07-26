// Duet/Duet/DuetTests/PeriodTracker/CyclePredictionEngineTests.swift
@testable import Duet
import Foundation
import Testing

struct CyclePredictionEngineTests {

    private let cal = Calendar(identifier: .gregorian)

    private func date(_ offset: Int, from base: Date = Date()) -> Date {
        cal.startOfDay(for: cal.date(byAdding: .day, value: offset, to: base)!)
    }

    private func periodStart(_ d: Date, owner: String = "_alice") -> CycleEvent {
        let e = CycleEvent()
        e.ownerUserID = owner
        e.eventDate = cal.startOfDay(for: d)
        e.typeRaw = CycleEventType.periodStart.rawValue
        return e
    }

    private func settings(owner: String = "_alice", cycle: Int = 28, period: Int = 5) -> CycleSettings {
        let s = CycleSettings()
        s.ownerUserID = owner
        s.averageCycleLength = cycle
        s.averagePeriodLength = period
        return s
    }

    @Test func predicts28DayCycleCorrectly() {
        let base = date(-28)
        let events = [periodStart(date(-56)), periodStart(base)]
        let p = CyclePredictionEngine.predictions(events: events, settings: settings())
        let expectedNext = cal.date(byAdding: .day, value: 28, to: base)!
        #expect(p.predictedNextPeriod == cal.startOfDay(for: expectedNext))
        #expect(p.averageCycleLength == 28)
    }

    @Test func averagesCyclesFromLastThree() {
        // gaps of 28, 30, 26 → avg = 28
        let s0 = date(-90)
        let s1 = cal.date(byAdding: .day, value: 28, to: s0)!
        let s2 = cal.date(byAdding: .day, value: 30, to: s1)!
        let s3 = cal.date(byAdding: .day, value: 26, to: s2)!
        let events = [periodStart(s0), periodStart(s1), periodStart(s2), periodStart(s3)]
        let p = CyclePredictionEngine.predictions(events: events, settings: settings())
        #expect(p.averageCycleLength == 28)
        #expect(p.confidence == .high)
    }

    @Test func handlesIrregularCycles() {
        // gaps 21, 40 → avg ~30.5 → rounds to 31
        let s0 = date(-61)
        let s1 = cal.date(byAdding: .day, value: 21, to: s0)!
        let s2 = cal.date(byAdding: .day, value: 40, to: s1)!
        let events = [periodStart(s0), periodStart(s1), periodStart(s2)]
        let p = CyclePredictionEngine.predictions(events: events, settings: settings())
        #expect(p.averageCycleLength == 31)
        #expect(p.confidence == .medium)
    }

    @Test func fertileWindowSpansSixDaysAroundOvulation() throws {
        let events = [periodStart(date(-28))]
        let p = CyclePredictionEngine.predictions(events: events, settings: settings())
        let start = try #require(p.fertileWindowStart)
        let end = try #require(p.fertileWindowEnd)
        let span = cal.dateComponents([.day], from: start, to: end).day ?? 0
        #expect(span == 6) // ovulation-5 .. ovulation+1 = 6 day delta
    }

    @Test func fallsBackToSettingsDefaultsWithNoHistory() {
        let p = CyclePredictionEngine.predictions(events: [], settings: settings(cycle: 30))
        #expect(p.confidence == .low)
        #expect(p.averageCycleLength == 30)
        #expect(p.predictedNextPeriod == nil)
    }

    @Test func currentPhase_menstrual_duringPeriod() {
        let events = [periodStart(date(-1))]
        let phase = CyclePredictionEngine.currentPhase(events: events, settings: settings(), today: Date())
        #expect(phase == .menstrual)
    }

    @Test func currentPhase_follicular_afterPeriodEnd() {
        // period (5d) ended 3 days ago, before ovulation
        let events = [periodStart(date(-8))]
        let phase = CyclePredictionEngine.currentPhase(events: events, settings: settings(), today: Date())
        #expect(phase == .follicular)
    }

    @Test func currentPhase_ovulatory_aroundPredictedOvulation() {
        // ovulation = nextPeriod-14 = (start+28)-14 = start+14. Put start 14 days ago.
        let events = [periodStart(date(-14))]
        let phase = CyclePredictionEngine.currentPhase(events: events, settings: settings(), today: Date())
        #expect(phase == .ovulatory)
    }

    @Test func currentPhase_luteal_beforeNextPeriod() {
        // start 20 days ago: past ovulation (day 14), before next period (day 28)
        let events = [periodStart(date(-20))]
        let phase = CyclePredictionEngine.currentPhase(events: events, settings: settings(), today: Date())
        #expect(phase == .luteal)
    }
}
