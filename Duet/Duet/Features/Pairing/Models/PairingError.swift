import CloudKit
import Foundation

enum PairingError: Error, Equatable, Sendable {
    case iCloudNotReady(ICloudReadiness)
    case cameraPermissionDenied
    case networkUnavailable
    case zoneBusy
    case serverRejected
    case shareTokenStale
    case notAuthenticated
    case alreadyPairedElsewhere(partnerName: String?)
    case manualCodeNotFound
    case manualCodeExpired
    case qrDecodeUnrecognized
    case scanFromPhotoNoBarcode
    case acceptFailedAfterRetries
    case restoreFoundNothing
    case unknown(String)
}

extension PairingError {
    enum Recovery: Sendable {
        case retry
        case regenerate
        case openSettings
        case dismiss
        case unpairAndContinue
    }

    var recovery: Recovery {
        switch self {
        case .iCloudNotReady, .cameraPermissionDenied, .notAuthenticated:
            return .openSettings
        case .alreadyPairedElsewhere:
            return .unpairAndContinue
        case .shareTokenStale:
            return .regenerate
        case .restoreFoundNothing:
            return .dismiss
        case .networkUnavailable, .zoneBusy, .serverRejected,
             .manualCodeNotFound, .manualCodeExpired,
             .qrDecodeUnrecognized, .scanFromPhotoNoBarcode,
             .acceptFailedAfterRetries, .unknown:
            return .retry
        }
    }

    var userFacing: (title: String, body: String) {
        switch self {
        case .iCloudNotReady:
            return ("iCloud isn't ready", "MyDuet needs iCloud to pair. Sign in to iCloud and turn on iCloud Drive.")
        case .cameraPermissionDenied:
            return ("Camera access is off", "Let MyDuet use your camera to scan your partner's QR.")
        case .networkUnavailable:
            return ("No internet connection", "Check your Wi-Fi or cellular and try again.")
        case .zoneBusy, .serverRejected:
            return ("Something went wrong", "iCloud is busy. Try again in a moment.")
        case .shareTokenStale:
            return ("Pair code expired", "We couldn't refresh your pair code. Try generating a new one.")
        case .notAuthenticated:
            return ("Sign in to iCloud", "Your iCloud session expired. Sign in again to keep pairing.")
        case .alreadyPairedElsewhere(let name):
            let partner = name ?? "someone"
            return ("You're already paired", "Unpair from \(partner) first to pair with a new partner. Your shared data stays safe for 30 days.")
        case .manualCodeNotFound:
            return ("Code not found", "Double-check the 9 characters or ask your partner to show a new code.")
        case .manualCodeExpired:
            return ("Code expired", "Codes are valid for 10 minutes. Ask your partner to show a new one.")
        case .qrDecodeUnrecognized:
            return ("That doesn't look right", "Make sure you're scanning a MyDuet pairing code.")
        case .scanFromPhotoNoBarcode:
            return ("No code found in that photo", "Try another photo, or use the code instead.")
        case .acceptFailedAfterRetries:
            return ("We couldn't connect", "Your partner's phone isn't responding. Ask them to check iCloud and try again.")
        case .restoreFoundNothing:
            return ("No partnership found", "We couldn't find an existing partnership on this iCloud account.")
        case .unknown(let detail):
            // Surface the underlying code/description so QA screenshots are diagnostic.
            return ("Something went wrong", "Please try again. (\(detail))")
        }
    }

    /// Maps a CKError into a typed `PairingError`. Returns `.unknown(...)` for unhandled codes.
    static func from(ckError: CKError) -> PairingError {
        switch ckError.code {
        case .networkUnavailable, .networkFailure:
            return .networkUnavailable
        case .zoneBusy:
            return .zoneBusy
        case .serverRejectedRequest:
            return .serverRejected
        case .alreadyShared:
            return .shareTokenStale
        case .unknownItem:
            // RecordResolveToken returning NOT_FOUND surfaces here when the share URL
            // points at a record/share that's been deleted (or never persisted server-side).
            // Treat as stale so the user gets "Pair code expired" instead of "Something went wrong".
            return .shareTokenStale
        case .notAuthenticated:
            return .notAuthenticated
        default:
            return .unknown(ckError.localizedDescription)
        }
    }
}
