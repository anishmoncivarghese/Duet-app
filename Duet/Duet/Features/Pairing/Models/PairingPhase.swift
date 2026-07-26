import Foundation

struct InviteState: Equatable, Sendable {
    let shareURL: URL
    let manualCode: String
}

enum PairingPhase: Equatable {
    case idle
    case preflight
    case choosingRole
    case inviting(InviteState)
    case scanning
    case enteringCode
    case connecting
    case exchangingNames
    case paired(Partnership)
    case error(PairingError)

    var isIdle: Bool { if case .idle = self { return true } else { return false } }
    var isInProgress: Bool {
        switch self {
        case .idle, .paired, .error: return false
        default: return true
        }
    }

    /// Allowed-transition guard. Used inside `PairingCoordinator` to reject invalid edges.
    // swiftlint:disable:next cyclomatic_complexity
    func canTransition(to next: PairingPhase) -> Bool {
        switch (self, next) {
        // Any phase can transition to error
        case (_, .error): return true
        // Any in-progress phase can be cancelled back to idle
        case (_, .idle): return true
        case (.idle, .preflight): return true
        case (.preflight, .choosingRole): return true
        case (.preflight, .error): return true
        case (.choosingRole, .inviting): return true
        case (.choosingRole, .scanning): return true
        case (.choosingRole, .enteringCode): return true
        case (.choosingRole, .connecting): return true   // inviter shows "Generating pair code…"
        case (.connecting, .inviting): return true       // after successful share creation
        case (.connecting, .choosingRole): return true   // back-out on failure
        case (.inviting, .connecting): return true
        case (.inviting, .exchangingNames): return true
        case (.inviting, .paired): return true
        case (.scanning, .connecting): return true
        case (.scanning, .enteringCode): return true
        case (.enteringCode, .connecting): return true
        case (.idle, .connecting): return true        // universal-link path bypasses choosingRole
        case (.idle, .paired): return true            // restore path bypasses flow
        case (.connecting, .exchangingNames): return true
        case (.connecting, .paired): return true
        case (.exchangingNames, .paired): return true
        case (.error, .preflight): return true       // retry resumes
        case (.error, .choosingRole): return true
        default:
            return false
        }
    }
}
