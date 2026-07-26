import CloudKit
import Testing

@testable import Duet

struct ICloudStatusTests {
    @Test func mapsAccountStatusToReady() {
        #expect(ICloudReadiness.from(
            accountStatus: .available,
            hasUbiquityToken: true
        ) == .ready)
    }

    @Test func mapsNoAccountToSignedOut() {
        #expect(ICloudReadiness.from(
            accountStatus: .noAccount,
            hasUbiquityToken: false
        ) == .notSignedIn)
    }

    @Test func mapsAvailableWithoutTokenToDriveDisabled() {
        #expect(ICloudReadiness.from(
            accountStatus: .available,
            hasUbiquityToken: false
        ) == .driveDisabled)
    }

    @Test func mapsRestricted() {
        #expect(ICloudReadiness.from(
            accountStatus: .restricted,
            hasUbiquityToken: false
        ) == .restricted)
    }

    @Test func mapsCouldNotDetermineToUnknown() {
        #expect(ICloudReadiness.from(
            accountStatus: .couldNotDetermine,
            hasUbiquityToken: false
        ) == .unknown)
    }
}
