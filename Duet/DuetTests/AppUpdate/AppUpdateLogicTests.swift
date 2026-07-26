@testable import Duet
import Foundation
import Testing

struct AppUpdateLogicTests {
    private func result(_ v: String, notes: String? = "What's new",
                        url: String? = "https://apps.apple.com/app/id1") -> AppStoreLookupResult {
        AppStoreLookupResult(version: v, releaseNotes: notes, trackViewUrl: url)
    }

    // MARK: - derive

    @Test func upToDate_whenVersionsEqual() {
        #expect(AppUpdateLogic.derive(currentVersion: "1.0", lookup: result("1.0")) == .upToDate)
    }

    @Test func updateAvailable_whenStoreNewer() {
        let s = AppUpdateLogic.derive(currentVersion: "1.0",
                                      lookup: result("1.1", notes: "Fixes", url: "https://apps.apple.com/x"))
        #expect(s == .updateAvailable(version: "1.1", notes: "Fixes", url: URL(string: "https://apps.apple.com/x")))
    }

    @Test func upToDate_whenLocalNewer_testflightAhead() {
        // Dev/TestFlight build ahead of the App Store must NOT show a nudge.
        #expect(AppUpdateLogic.derive(currentVersion: "1.2", lookup: result("1.1")) == .upToDate)
    }

    @Test func upToDate_whenNoLookup_offlineOrPrelaunch() {
        #expect(AppUpdateLogic.derive(currentVersion: "1.0", lookup: nil) == .upToDate)
    }

    @Test func updateAvailable_nilURL_whenTrackUrlEmpty() {
        let s = AppUpdateLogic.derive(currentVersion: "1.0", lookup: result("1.1", url: ""))
        if case .updateAvailable(_, _, let url) = s { #expect(url == nil) }
        else { Issue.record("expected .updateAvailable, got \(s)") }
    }

    // MARK: - isNewer (semver, component-wise)

    @Test func semver_1_10_isNewerThan_1_2() {
        #expect(AppUpdateLogic.isNewer("1.10", than: "1.2") == true)
        #expect(AppUpdateLogic.isNewer("1.2", than: "1.10") == false)
    }

    @Test func semver_patchLevels() {
        #expect(AppUpdateLogic.isNewer("1.0.1", than: "1.0") == true)
        #expect(AppUpdateLogic.isNewer("1.0", than: "1.0.0") == false)
        #expect(AppUpdateLogic.isNewer("2.0", than: "1.9.9") == true)
    }

    @Test func semver_malformedTreatedAsZero() {
        #expect(AppUpdateLogic.isNewer("1.x", than: "1.0") == false)   // [1,0] vs [1,0]
        #expect(AppUpdateLogic.isNewer("1.1", than: "") == true)
    }

    // MARK: - service (fake gateway)

    private struct FakeLookup: AppVersionLookup {
        let result: AppStoreLookupResult?
        let shouldThrow: Bool
        func fetchLatest() async throws -> AppStoreLookupResult? {
            if shouldThrow { throw URLError(.notConnectedToInternet) }
            return result
        }
    }

    @MainActor
    @Test func service_setsUpdateAvailable_onNewerStore() async {
        let svc = AppUpdateService(
            gateway: FakeLookup(result: AppStoreLookupResult(version: "1.1", releaseNotes: nil, trackViewUrl: "https://x"), shouldThrow: false),
            currentVersion: "1.0")
        await svc.refresh()
        #expect(svc.status == .updateAvailable(version: "1.1", notes: nil, url: URL(string: "https://x")))
    }

    @MainActor
    @Test func service_staysUpToDate_onError() async {
        let svc = AppUpdateService(gateway: FakeLookup(result: nil, shouldThrow: true), currentVersion: "1.0")
        await svc.refresh()
        #expect(svc.status == .upToDate)
    }
}
