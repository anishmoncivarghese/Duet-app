import CloudKit
import Foundation
import Observation
import SwiftData

/// Manages fetching the partner's location from CloudKit and exposing it to FindView.
/// Upload of this device's own location is handled by LocationUploadService.shared.
@Observable
@MainActor
final class FindCoordinator {
    var partnerLocation: LocationEnv?
    var fetchError: Error?

    /// State of an in-flight "Request location" round-trip (requester side).
    enum LocationRequestState: Equatable {
        case idle
        case requesting               // request written; fast-polling for a fresh fix
        case fresh                    // a newer fix arrived
        case timedOut                 // nothing fresh within the window
        case partnerWhenInUseFallback // partner likely needs to open the app
    }
    var requestState: LocationRequestState = .idle

    private var gateway: (any LocationGateway)?
    private var partnerSlotKey = ""
    private var requestKeyForPartner = ""
    private var myUserRecordName = ""
    private var requestBaseline: Date?
    private var requestTask: Task<Void, Never>?
    private var isConfigured = false
    private var refreshTask: Task<Void, Never>?

    /// Pure: the request-slot key for a given partner role + zone owner. The requester
    /// writes to the TARGET's slot; mirrors the `duet-loc-<a|b>-<owner>` location slots.
    static func requestKey(iAmPartnerA: Bool, zoneOwner: String) -> String {
        "duet-locreq-\(iAmPartnerA ? "b" : "a")-\(zoneOwner)"
    }

    /// Pure: a fetched fix is "fresh" iff its timestamp is newer than the baseline
    /// captured when the request was sent.
    static func isFresher(partnerUpdatedAt: Date?, baseline: Date?) -> Bool {
        guard let updated = partnerUpdatedAt else { return false }
        return updated > (baseline ?? .distantPast)
    }

    /// Sets up the partner-fetch gateway. Idempotent — safe to call multiple times.
    func setupIfNeeded(partnership: Partnership) {
        guard !isConfigured, partnership.pairingStatus == .active else { return }
        isConfigured = true

        let myRecordName = UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
        let zoneOwner = partnership.iAmPartnerA ? myRecordName : partnership.partnerZoneOwnerName
        partnerSlotKey = "duet-loc-\(partnership.iAmPartnerA ? "b" : "a")-\(zoneOwner)"
        requestKeyForPartner = Self.requestKey(iAmPartnerA: partnership.iAmPartnerA, zoneOwner: zoneOwner)
        myUserRecordName = myRecordName

        let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
        gateway = LiveLocationGateway(container: ck)

        startRefreshLoop()
    }

    /// Test seam — inject a fake gateway + known keys without touching CloudKit/loops.
    func configureForTesting(gateway: any LocationGateway, partnerSlotKey: String,
                             requestKeyForPartner: String, myUserRecordName: String) {
        self.gateway = gateway
        self.partnerSlotKey = partnerSlotKey
        self.requestKeyForPartner = requestKeyForPartner
        self.myUserRecordName = myUserRecordName
        self.isConfigured = true
    }

    // MARK: - Request location (on-demand refresh)

    /// Ask the partner's device to upload a fresh fix. Debounced (one in-flight),
    /// then fast-polls until a newer fix arrives or the window elapses.
    func requestPartnerLocation() async {
        guard requestState != .requesting else { return }              // debounce
        guard let gateway, !requestKeyForPartner.isEmpty, !myUserRecordName.isEmpty else { return }
        requestBaseline = partnerLocation?.updatedAt
        requestState = .requesting
        let env = LocationRequestEnv(
            requesterUserRecordName: myUserRecordName,
            requestedAt: Date(),
            requestID: UUID().uuidString
        )
        try? await gateway.writeLocationRequest(env, requestKey: requestKeyForPartner)
        startRequestPollLoop()
    }

    private func startRequestPollLoop() {
        requestTask?.cancel()
        let gateway = self.gateway
        let key = requestKeyForPartner
        requestTask = Task {
            let deadline = Date().addingTimeInterval(45)
            while !Task.isCancelled && Date() < deadline {
                try? await Task.sleep(for: .seconds(3))
                await refreshPartnerLocation()
                if Self.isFresher(partnerUpdatedAt: partnerLocation?.updatedAt, baseline: requestBaseline) {
                    requestState = .fresh
                    try? await gateway?.deleteLocationRequest(requestKey: key)
                    return
                }
            }
            if requestState == .requesting { requestState = .timedOut }
            try? await gateway?.deleteLocationRequest(requestKey: key)
        }
    }

    /// Reset the button back to idle (e.g. after showing "fresh"/"timed out").
    func resetRequestState() {
        requestTask?.cancel()
        requestState = .idle
    }

    func refreshPartnerLocation() async {
        guard let gateway, !partnerSlotKey.isEmpty else { return }
        do {
            partnerLocation = try await gateway.fetchPartnerLocation(slotKey: partnerSlotKey)
        } catch {
            fetchError = error
        }
    }

    private func startRefreshLoop() {
        refreshTask?.cancel()
        refreshTask = Task {
            while !Task.isCancelled {
                await refreshPartnerLocation()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    func cancelLoops() {
        refreshTask?.cancel()
        requestTask?.cancel()
    }
}
