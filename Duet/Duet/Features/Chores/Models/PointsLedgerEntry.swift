// Duet/Duet/Features/Chores/Models/PointsLedgerEntry.swift
import Foundation
import SwiftData

@Model final class PointsLedgerEntry {
    var id: UUID = UUID()
    var earnedByPartnerA: Bool = true
    var points: Int = 0
    var choreTitle: String = ""
    var choreInstanceId: UUID? = nil
    var isBonus: Bool = false
    var earnedAt: Date = Date()
    var monthKey: String = ""     // "2026-05" in UTC

    init(
        id: UUID = UUID(),
        earnedByPartnerA: Bool = true,
        points: Int = 0,
        choreTitle: String = "",
        choreInstanceId: UUID? = nil,
        isBonus: Bool = false,
        earnedAt: Date = Date(),
        monthKey: String = PointsLedgerEntry.currentMonthKey()
    ) {
        self.id = id
        self.earnedByPartnerA = earnedByPartnerA
        self.points = points
        self.choreTitle = choreTitle
        self.choreInstanceId = choreInstanceId
        self.isBonus = isBonus
        self.earnedAt = earnedAt
        self.monthKey = monthKey
    }

    static func currentMonthKey() -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let comps = cal.dateComponents([.year, .month], from: Date())
        return String(format: "%04d-%02d", comps.year!, comps.month!)
    }

    /// Month key ("YYYY-MM" UTC) for an arbitrary date — used to bucket
    /// redemptions (which don't store a monthKey) into the same audit timeline.
    static func monthKey(for date: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let comps = cal.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", comps.year!, comps.month!)
    }
}
