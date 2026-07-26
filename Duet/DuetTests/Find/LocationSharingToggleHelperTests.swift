import CoreLocation
import Testing
@testable import Duet

/// The You-tab "Share my location" toggle must never claim sharing is on before the
/// user has granted OS location permission (App Store Guideline 5.1.5 — build 2 of
/// v1.1 was rejected because the toggle defaulted to ON with no consent prompt ever shown).
struct LocationSharingToggleHelperTests {

    // MARK: - Displayed state

    @Test func toggleIsOffWhenPermissionNotDetermined() {
        #expect(LocationSharingToggleHelper.isOn(authStatus: .notDetermined, sharingEnabled: true) == false)
    }

    @Test func toggleIsOffWhenPermissionDenied() {
        #expect(LocationSharingToggleHelper.isOn(authStatus: .denied, sharingEnabled: true) == false)
        #expect(LocationSharingToggleHelper.isOn(authStatus: .restricted, sharingEnabled: true) == false)
    }

    @Test func toggleIsOnOnlyWhenAuthorizedAndSharingEnabled() {
        #expect(LocationSharingToggleHelper.isOn(authStatus: .authorizedAlways, sharingEnabled: true) == true)
        #expect(LocationSharingToggleHelper.isOn(authStatus: .authorizedWhenInUse, sharingEnabled: true) == true)
        #expect(LocationSharingToggleHelper.isOn(authStatus: .authorizedAlways, sharingEnabled: false) == false)
    }

    // MARK: - Flip actions

    @Test func flippingOnWithNoDeterminationRequestsPermission() {
        #expect(LocationSharingToggleHelper.actionForFlip(to: true, authStatus: .notDetermined)
                == .requestPermission)
    }

    @Test func flippingOnWhenDeniedPointsToSettings() {
        #expect(LocationSharingToggleHelper.actionForFlip(to: true, authStatus: .denied) == .openSettings)
        #expect(LocationSharingToggleHelper.actionForFlip(to: true, authStatus: .restricted) == .openSettings)
    }

    @Test func flippingOnWhenAuthorizedEnablesSharing() {
        #expect(LocationSharingToggleHelper.actionForFlip(to: true, authStatus: .authorizedAlways)
                == .setSharing(true))
        #expect(LocationSharingToggleHelper.actionForFlip(to: true, authStatus: .authorizedWhenInUse)
                == .setSharing(true))
    }

    @Test func flippingOffAlwaysDisablesSharing() {
        #expect(LocationSharingToggleHelper.actionForFlip(to: false, authStatus: .authorizedAlways)
                == .setSharing(false))
        #expect(LocationSharingToggleHelper.actionForFlip(to: false, authStatus: .notDetermined)
                == .setSharing(false))
    }
}
