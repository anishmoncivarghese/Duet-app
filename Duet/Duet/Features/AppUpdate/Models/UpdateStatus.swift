// Duet/Duet/Duet/Features/AppUpdate/Models/UpdateStatus.swift
import Foundation

/// Subset of Apple's iTunes Lookup API response for this app.
struct AppStoreLookupResult: Equatable, Sendable {
    let version: String          // CFBundleShortVersionString live on the App Store
    let releaseNotes: String?
    let trackViewUrl: String?    // App Store product page URL
}

/// Whether a newer App Store version is available to show in the Home carousel.
enum UpdateStatus: Equatable, Sendable {
    case upToDate
    case updateAvailable(version: String, notes: String?, url: URL?)
}

enum AppUpdateLogic {
    /// Derives update status from the running version vs. the App Store one. A
    /// missing lookup (offline, or app not on the App Store yet pre-launch) ⇒
    /// `.upToDate`, so we never show a false "update available".
    static func derive(currentVersion: String, lookup: AppStoreLookupResult?) -> UpdateStatus {
        guard let lookup, isNewer(lookup.version, than: currentVersion) else { return .upToDate }
        return .updateAvailable(
            version: lookup.version,
            notes: lookup.releaseNotes,
            url: lookup.trackViewUrl.flatMap(URL.init(string:))
        )
    }

    /// True iff `candidate` is a strictly newer semantic version than `current`,
    /// compared component-wise (so 1.10 > 1.2). Missing/garbage components = 0.
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = components(candidate), b = components(current)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    private static func components(_ v: String) -> [Int] {
        v.split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 }
    }
}
