// Duet/Duet/App/VersionHeal.swift
//
// After every app UPDATE, clears all per-feature CloudKit change tokens so each
// feature's next fetch is a FULL zone fetch that re-upserts every cloud record.
//
// Why: token-based incremental fetch (build 259) is correct for deletions and
// efficiency, but it removed the accidental self-healing of the old always-full
// fetch — if a local row is ever lost out-of-band (e.g. an
// NSPersistentCloudKitContainer mirroring reset deleting SwiftData rows), the
// incremental fetch reports "no changes" and the loss becomes permanent and
// user-visible (2026-06-12/13 "Test plan" calendar event vanished twice).
//
// Running the heal exactly once per build number means: every update re-verifies
// the local store against the cloud. Full fetches are pure upserts — they can
// only ADD/refresh records, never remove them — so this is risk-free by design.
import Foundation

enum VersionHeal {
    private static let lastHealedBuildKey = "duet.versionHeal.lastBuild"

    /// Every feature's change-token key (some carry per-user/per-role suffixes,
    /// so these are matched as prefixes).
    private static let tokenKeyPrefixes = [
        "duet.calendar.changeToken",
        "duet.chores.changeToken",
        "duet.expenses.changeToken",
        "duet.friction.changeToken",
        "duet.step.changeToken",
        "duet.journal.changeToken",
        "duet.cycle.changeToken",
        "duet.rewards.changeToken",
        "duet.rules.changeToken",
        "duet.shopping.changeToken",
        "com.anishvarghese.Duet.zoneChangeToken"   // messaging
    ]

    static func runIfNeeded() {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: lastHealedBuildKey) != build else { return }
        for key in defaults.dictionaryRepresentation().keys
        where tokenKeyPrefixes.contains(where: { key.hasPrefix($0) }) {
            defaults.removeObject(forKey: key)
        }
        defaults.set(build, forKey: lastHealedBuildKey)
    }
}
