@testable import Duet
import CloudKit
import Testing

struct PairingErrorTests {
    @Test func iCloudNotReady_recovery_isOpenSettings() {
        let e = PairingError.iCloudNotReady(.notSignedIn)
        #expect(e.recovery == .openSettings)
    }

    @Test func networkUnavailable_recovery_isRetry() {
        #expect(PairingError.networkUnavailable.recovery == .retry)
    }

    @Test func zoneBusy_recovery_isRetry() {
        #expect(PairingError.zoneBusy.recovery == .retry)
    }

    @Test func alreadyPairedElsewhere_recovery_isUnpairAndContinue() {
        #expect(PairingError.alreadyPairedElsewhere(partnerName: "Priya").recovery == .unpairAndContinue)
    }

    @Test func cameraPermissionDenied_recovery_isOpenSettings() {
        #expect(PairingError.cameraPermissionDenied.recovery == .openSettings)
    }

    @Test func manualCodeExpired_recovery_isRetry() {
        #expect(PairingError.manualCodeExpired.recovery == .retry)
    }

    @Test func restoreFoundNothing_recovery_isDismiss() {
        #expect(PairingError.restoreFoundNothing.recovery == .dismiss)
    }

    @Test func userFacingCopyIsNonEmpty() {
        let cases: [PairingError] = [
            .iCloudNotReady(.notSignedIn),
            .cameraPermissionDenied,
            .networkUnavailable,
            .zoneBusy,
            .serverRejected,
            .shareTokenStale,
            .notAuthenticated,
            .alreadyPairedElsewhere(partnerName: nil),
            .manualCodeNotFound,
            .manualCodeExpired,
            .qrDecodeUnrecognized,
            .scanFromPhotoNoBarcode,
            .restoreFoundNothing
        ]
        for e in cases {
            #expect(!e.userFacing.title.isEmpty)
            #expect(!e.userFacing.body.isEmpty)
        }
    }
}
