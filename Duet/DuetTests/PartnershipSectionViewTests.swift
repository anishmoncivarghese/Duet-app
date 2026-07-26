@testable import Duet
import Foundation
import Testing

@MainActor
struct PartnershipSectionViewTests {
    @Test func soloState_whenNoPartnership() {
        let v = PartnershipSectionView(
            partnership: nil, coordinatorPhase: .idle,
            onPair: {}, onReinvite: {}, onRequestUnpair: {}, onEditName: {}
        )
        if case .solo = v.derivedState { } else { Issue.record("expected .solo") }
    }

    @Test func soloState_whenPartnershipIsSolo() {
        let v = PartnershipSectionView(
            partnership: Partnership(pairingStatus: .solo), coordinatorPhase: .idle,
            onPair: {}, onReinvite: {}, onRequestUnpair: {}, onEditName: {}
        )
        if case .solo = v.derivedState { } else { Issue.record("expected .solo") }
    }

    @Test func activeState_whenPairingStatusIsActive() {
        let p = Partnership(partnerADisplayName: "A", partnerBDisplayName: "B", pairingStatus: .active)
        let v = PartnershipSectionView(
            partnership: p, coordinatorPhase: .idle,
            onPair: {}, onReinvite: {}, onRequestUnpair: {}, onEditName: {}
        )
        if case .active(let partnership) = v.derivedState { #expect(partnership === p) } else {
            Issue.record("expected .active")
        }
    }

    @Test func pendingInviterState_whenCoordinatorInInviting() {
        let state = InviteState(shareURL: URL(string: "https://x")!, manualCode: "A1B2C3D4E")
        let v = PartnershipSectionView(
            partnership: Partnership(pairingStatus: .pending), coordinatorPhase: .inviting(state),
            onPair: {}, onReinvite: {}, onRequestUnpair: {}, onEditName: {}
        )
        if case .pendingInviter = v.derivedState { } else { Issue.record("expected .pendingInviter") }
    }

    @Test func unpairedWithinWindow_whenUnpairedAtIsRecent() {
        let p = Partnership(pairingStatus: .unpaired)
        p.unpairedAt = Date().addingTimeInterval(-60 * 60 * 24)   // 1d ago
        let v = PartnershipSectionView(
            partnership: p, coordinatorPhase: .idle,
            onPair: {}, onReinvite: {}, onRequestUnpair: {}, onEditName: {}
        )
        if case .unpairedWithinWindow = v.derivedState { } else { Issue.record("expected .unpairedWithinWindow") }
    }

    @Test func unpairedExpired_whenUnpairedAtIsOlderThan30d() {
        let p = Partnership(pairingStatus: .unpaired)
        p.unpairedAt = Date().addingTimeInterval(-60 * 60 * 24 * 31)   // 31d ago
        let v = PartnershipSectionView(
            partnership: p, coordinatorPhase: .idle,
            onPair: {}, onReinvite: {}, onRequestUnpair: {}, onEditName: {}
        )
        if case .unpairedExpired = v.derivedState { } else { Issue.record("expected .unpairedExpired") }
    }
}
