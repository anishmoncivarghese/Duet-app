import CloudKit
import CoreLocation
import Foundation
import Observation
import UIKit
import UserNotifications

/// Singleton that owns CLLocationManager and uploads this device's location to CloudKit.
///
/// Lives outside the SwiftUI view hierarchy so it works when:
///   - App is in background (significant-change monitoring wakes it periodically)
///   - App is re-launched by iOS after an OS kill (handleBackgroundLaunch called from AppDelegate)
///   - User has never opened the Find screen (upload starts from HomeView on appear)
///
/// Partnership info is cached in UserDefaults on first setup so background re-launches
/// can configure the gateway without SwiftData being loaded.
@Observable
@MainActor
final class LocationUploadService: NSObject {

    static let shared = LocationUploadService()

    // MARK: - Public state

    var lastLocation: CLLocation?
    var authStatus: CLAuthorizationStatus = .notDetermined
    var isSharingLocation = false
    var uploadError: String?
    /// Persisted on/off switch for outgoing location sharing — separate from the OS
    /// authorization status. Defaults to true so existing users see no behavior change.
    private(set) var sharingEnabled: Bool = UserDefaults.standard.object(forKey: SharingKey.enabled) as? Bool ?? true

    // MARK: - Private

    private let manager = CLLocationManager()
    private var gateway: (any LocationGateway)?
    private var mySlotKey = ""
    private var myUserRecordName = ""
    private var isConfigured = false
    private var uploadTask: Task<Void, Never>?
    private var requestKeyForMe = ""
    private var fulfillContinuation: CheckedContinuation<CLLocation?, Never>?

    // UserDefaults keys for background-launch cache
    private enum CacheKey {
        static let slotKey = "duet.location.mySlotKey"
        static let zoneOwner = "duet.location.zoneOwner"
        static let iAmInviter = "duet.location.iAmInviter"
        static let requestKey = "duet.location.myRequestKey"
    }

    private enum SharingKey {
        static let enabled = "duet.location.sharingEnabled"
    }

    private override init() {
        super.init()
        manager.delegate = self
        // Nearest-ten-metres gives room/building-level precision while actively
        // sharing — the old 100 m read as "1.3 km away" in the same room.
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.distanceFilter = 25
        authStatus = manager.authorizationStatus
    }

    // MARK: - Setup

    /// Configure and start uploading. Idempotent — safe to call multiple times.
    func setupIfNeeded(partnership: Partnership) {
        guard !isConfigured, partnership.pairingStatus == .active else { return }
        isConfigured = true

        myUserRecordName = UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
        // Slot keys use the zone owner's (inviter's) record name as a namespace so both
        // partners can derive them independently without any extra handshake.
        let zoneOwner = partnership.iAmPartnerA ? myUserRecordName : partnership.partnerZoneOwnerName
        mySlotKey = "duet-loc-\(partnership.iAmPartnerA ? "a" : "b")-\(zoneOwner)"

        let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
        gateway = LiveLocationGateway(container: ck)

        // Cache slot key for background re-launch (no SwiftData available then)
        UserDefaults.standard.set(mySlotKey, forKey: CacheKey.slotKey)

        // My own request slot — the partner writes here to ask me for a fresh fix;
        // I subscribe so a request silently wakes this device. (Opposite letter to slot.)
        requestKeyForMe = "duet-locreq-\(partnership.iAmPartnerA ? "a" : "b")-\(zoneOwner)"
        UserDefaults.standard.set(requestKeyForMe, forKey: CacheKey.requestKey)
        let reqKey = requestKeyForMe
        if let gw = gateway {
            Task { try? await gw.ensureLocationRequestSubscription(requestKey: reqKey) }
        }

        startMonitoring()
        startUploadLoop()
    }

    /// Called from AppDelegate when iOS re-launches the app due to a significant location change.
    /// SwiftData is not available yet — uses UserDefaults cache to configure the gateway.
    func handleBackgroundLaunch() {
        guard sharingEnabled else { return }
        // Re-registering ensures the delegate fires with the location that triggered the wake.
        manager.startMonitoringSignificantLocationChanges()

        guard !isConfigured else { return }

        let slotKey = UserDefaults.standard.string(forKey: CacheKey.slotKey) ?? ""
        guard !slotKey.isEmpty else { return }

        mySlotKey = slotKey
        myUserRecordName = UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
        let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
        gateway = LiveLocationGateway(container: ck)
        isConfigured = true

        startUploadLoop()
    }

    func requestAlwaysAuthorization() {
        manager.requestAlwaysAuthorization()
    }

    /// The one entry point for the You-tab toggle. Turning sharing off actually stops
    /// CLLocationManager (real battery savings, not just skipping the upload) and tells
    /// the partner via one best-effort final write. Turning it on resumes immediately —
    /// no new permission prompt, since OS authorization is untouched by this switch.
    func setSharingEnabled(_ enabled: Bool) {
        guard enabled != sharingEnabled else { return }
        sharingEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: SharingKey.enabled)

        if enabled {
            startMonitoring()
            startUploadLoop()
            return
        }

        manager.stopUpdatingLocation()
        manager.stopMonitoringSignificantLocationChanges()
        uploadTask?.cancel()
        isSharingLocation = false

        guard let gateway, !mySlotKey.isEmpty, let last = lastLocation else { return }
        let env = LocationEnv(
            userRecordName: myUserRecordName,
            latitude: last.coordinate.latitude,
            longitude: last.coordinate.longitude,
            accuracy: last.horizontalAccuracy,
            updatedAt: Date(),
            batteryLevel: batteryLevel(),
            isCharging: isCharging(),
            sharingEnabled: false
        )
        Task { try? await gateway.saveMyLocation(env, slotKey: mySlotKey) }
    }

    // MARK: - On-demand fulfilment (partner asked for a fresh fix)

    /// Wakes on a silent push from the partner's "Request location": grabs ONE
    /// high-accuracy fix and uploads it. Always-auth fetches in the background;
    /// While-Using backgrounded can't read location → nudge the user to open the app.
    func fulfillLocationRequest() async {
        guard sharingEnabled else { return }
        if !isConfigured { handleBackgroundLaunch() }
        guard let gateway, !mySlotKey.isEmpty else { return }

        let status = manager.authorizationStatus
        let inBackground = UIApplication.shared.applicationState != .active
        if status == .authorizedWhenInUse && inBackground { postOpenAppNotification(); return }
        guard status == .authorizedAlways || status == .authorizedWhenInUse else {
            postOpenAppNotification(); return
        }

        // Single best-accuracy fix, time-boxed; revert accuracy afterwards (battery).
        let previous = manager.desiredAccuracy
        manager.desiredAccuracy = kCLLocationAccuracyBest
        defer { manager.desiredAccuracy = previous }

        let fix: CLLocation? = await withCheckedContinuation { cont in
            fulfillContinuation = cont
            manager.requestLocation()
            Task { try? await Task.sleep(for: .seconds(20)); self.resumeFulfill(nil) }
        }
        guard let fix else { return }
        let env = LocationEnv(
            userRecordName: myUserRecordName,
            latitude: fix.coordinate.latitude,
            longitude: fix.coordinate.longitude,
            accuracy: fix.horizontalAccuracy,
            updatedAt: Date(),
            batteryLevel: batteryLevel(),
            isCharging: isCharging(),
            sharingEnabled: sharingEnabled
        )
        try? await gateway.saveMyLocation(env, slotKey: mySlotKey)
    }

    private func resumeFulfill(_ location: CLLocation?) {
        fulfillContinuation?.resume(returning: location)
        fulfillContinuation = nil
    }

    private func postOpenAppNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Location request"
        content.body = "Your partner wants to see your location — open Duet."
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "locreq.open", content: content, trigger: nil)
        )
    }

    private func batteryLevel() -> Float? {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        return level >= 0 ? level : nil
    }

    private func isCharging() -> Bool? {
        UIDevice.current.isBatteryMonitoringEnabled = true
        switch UIDevice.current.batteryState {
        case .charging, .full: return true
        case .unplugged:       return false
        default:               return nil
        }
    }

    // MARK: - Private

    private func startMonitoring() {
        guard sharingEnabled else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways:
            manager.startUpdatingLocation()
            manager.startMonitoringSignificantLocationChanges()
        case .authorizedWhenInUse:
            manager.startUpdatingLocation()
        default:
            break
        }
    }

    private func startUploadLoop() {
        uploadTask?.cancel()
        uploadTask = Task {
            var lastUploadedLocation: CLLocation?
            var lastUploadTime: Date = .distantPast
            while !Task.isCancelled {
                if let location = lastLocation,
                   let gateway,
                   !mySlotKey.isEmpty {
                    let movedEnough: Bool
                    if let last = lastUploadedLocation {
                        movedEnough = location.distance(from: last) > 50
                    } else {
                        movedEnough = true
                    }
                    let heartbeat = Date().timeIntervalSince(lastUploadTime) > 600
                    if movedEnough || heartbeat {
                        let env = LocationEnv(
                            userRecordName: myUserRecordName,
                            latitude: location.coordinate.latitude,
                            longitude: location.coordinate.longitude,
                            accuracy: location.horizontalAccuracy,
                            updatedAt: Date(),
                            batteryLevel: nil,
                            isCharging: nil,
                            sharingEnabled: sharingEnabled
                        )
                        do {
                            try await gateway.saveMyLocation(env, slotKey: mySlotKey)
                            lastUploadedLocation = location
                            lastUploadTime = Date()
                            isSharingLocation = true
                            uploadError = nil
                        } catch {
                            isSharingLocation = false
                            let ck = error as? CKError
                            uploadError = "CK \(ck?.errorCode ?? -1): \(error.localizedDescription)"
                        }
                    }
                }
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationUploadService: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            self.lastLocation = loc
            self.resumeFulfill(loc)   // satisfy any pending on-demand one-shot
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.authStatus = manager.authorizationStatus
            if manager.authorizationStatus == .authorizedAlways
                || manager.authorizationStatus == .authorizedWhenInUse {
                self.startMonitoring()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        // Transient GPS errors are normal — ignore, next didUpdateLocations will succeed.
        // But unblock a pending on-demand one-shot so it can fall through to timeout.
        Task { @MainActor in self.resumeFulfill(nil) }
    }
}
