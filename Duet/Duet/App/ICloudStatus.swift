import CloudKit
import Foundation
import Observation

enum ICloudReadiness: Equatable, Sendable {
    case ready
    case notSignedIn
    case driveDisabled
    case restricted
    case unknown

    static func from(accountStatus: CKAccountStatus, hasUbiquityToken: Bool) -> ICloudReadiness {
        switch accountStatus {
        case .available:
            hasUbiquityToken ? .ready : .driveDisabled
        case .noAccount:
            .notSignedIn
        case .restricted:
            .restricted
        case .couldNotDetermine, .temporarilyUnavailable:
            .unknown
        @unknown default:
            .unknown
        }
    }
}

@Observable
@MainActor
final class ICloudStatus {
    private(set) var readiness: ICloudReadiness = .unknown

    func refresh() async {
        let status = (try? await CKContainer.default().accountStatus()) ?? .couldNotDetermine
        let hasToken = FileManager.default.ubiquityIdentityToken != nil
        readiness = ICloudReadiness.from(accountStatus: status, hasUbiquityToken: hasToken)
    }
}
