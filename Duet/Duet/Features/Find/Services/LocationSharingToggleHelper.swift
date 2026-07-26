import CoreLocation

/// What the You-tab "Share my location" toggle should do when the user flips it.
enum LocationSharingToggleAction: Equatable {
    /// No OS decision yet — ask iOS to show the location permission prompt.
    case requestPermission
    /// Permission denied/restricted — the only way forward is the Settings app.
    case openSettings
    /// Already authorized — just flip the app-level sharing switch.
    case setSharing(Bool)
}

/// Pure decision logic for the "Share my location" toggle. The toggle must read OFF
/// until the user has actually granted OS location permission — showing it ON before
/// any consent prompt is what got v1.1 build 2 rejected under Guideline 5.1.5.
enum LocationSharingToggleHelper {

    static func isOn(authStatus: CLAuthorizationStatus, sharingEnabled: Bool) -> Bool {
        isAuthorized(authStatus) && sharingEnabled
    }

    static func actionForFlip(to newValue: Bool, authStatus: CLAuthorizationStatus) -> LocationSharingToggleAction {
        guard newValue else { return .setSharing(false) }
        switch authStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            return .setSharing(true)
        case .denied, .restricted:
            return .openSettings
        default:
            return .requestPermission
        }
    }

    private static func isAuthorized(_ status: CLAuthorizationStatus) -> Bool {
        status == .authorizedAlways || status == .authorizedWhenInUse
    }
}
