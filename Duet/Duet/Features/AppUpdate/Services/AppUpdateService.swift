// Duet/Duet/Duet/Features/AppUpdate/Services/AppUpdateService.swift
import Foundation

/// Observable App Store update checker. The Home carousel reads `status` to show
/// (or hide) an "Update available" card. Fully automatic — no record to maintain;
/// reflects each App Store release on its own. Fails silently/offline and treats
/// a not-yet-on-store app as up to date, so it never shows a false nudge.
@MainActor
@Observable
final class AppUpdateService {
    private(set) var status: UpdateStatus = .upToDate
    private let gateway: AppVersionLookup
    private let currentVersion: String

    init(gateway: AppVersionLookup = LiveAppStoreLookup(),
         currentVersion: String = Bundle.main.shortVersionString) {
        self.gateway = gateway
        self.currentVersion = currentVersion
    }

    func refresh() async {
        let result = (try? await gateway.fetchLatest()) ?? nil
        status = AppUpdateLogic.derive(currentVersion: currentVersion, lookup: result)
    }
}
