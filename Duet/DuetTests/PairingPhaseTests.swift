@testable import Duet
import Foundation
import Testing

struct PairingPhaseTests {
    @Test func idleIsInitial() {
        let phase: PairingPhase = .idle
        #expect(phase.isIdle)
        #expect(!phase.isInProgress)
    }

    @Test func invitingIsInProgress() {
        let state = InviteState(shareURL: URL(string: "https://example.com/s")!, manualCode: "ABC123DEF")
        let phase: PairingPhase = .inviting(state)
        #expect(!phase.isIdle)
        #expect(phase.isInProgress)
    }

    @Test func errorPhaseCarriesPayload() {
        let phase: PairingPhase = .error(.networkUnavailable)
        if case .error(let e) = phase {
            #expect(e == .networkUnavailable)
        } else {
            Issue.record("expected .error phase")
        }
    }

    @Test func canTransitionFromIdleToPreflight() {
        #expect(PairingPhase.idle.canTransition(to: .preflight))
    }

    @Test func cannotJumpFromIdleToPaired() {
        let stub = Partnership(pairingStatus: .active)
        #expect(!PairingPhase.idle.canTransition(to: .paired(stub)))
    }
}
