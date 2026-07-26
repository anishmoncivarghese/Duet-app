// Duet/Duet/Duet/Features/AppUpdate/Services/AppVersionLookup.swift
import Foundation

protocol AppVersionLookup: Sendable {
    /// Latest App Store entry for this app, or nil if it isn't on the store yet.
    func fetchLatest() async throws -> AppStoreLookupResult?
}

/// Queries Apple's public iTunes Lookup API — no auth, no backend, fully
/// automatic (Apple reflects each new App Store release within a few hours).
/// Returns nil pre-launch when the app isn't on the App Store. Note: this does
/// NOT see TestFlight builds — TestFlight notifies beta testers natively, so the
/// in-app card is for App Store users.
struct LiveAppStoreLookup: AppVersionLookup {
    let bundleID: String

    init(bundleID: String = Bundle.main.bundleIdentifier ?? "com.anishvarghese.Duet") {
        self.bundleID = bundleID
    }

    func fetchLatest() async throws -> AppStoreLookupResult? {
        var comps = URLComponents(string: "https://itunes.apple.com/lookup")
        comps?.queryItems = [URLQueryItem(name: "bundleId", value: bundleID)]
        guard let url = comps?.url else { return nil }
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, _) = try await URLSession.shared.data(for: req)
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard let first = decoded.results.first else { return nil }
        return AppStoreLookupResult(version: first.version,
                                    releaseNotes: first.releaseNotes,
                                    trackViewUrl: first.trackViewUrl)
    }

    private struct Response: Decodable { let results: [Entry] }
    private struct Entry: Decodable {
        let version: String
        let releaseNotes: String?
        let trackViewUrl: String?
    }
}

extension Bundle {
    /// Marketing version (CFBundleShortVersionString), e.g. "1.0".
    var shortVersionString: String {
        (infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0"
    }
}
