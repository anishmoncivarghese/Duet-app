@testable import Duet
import Foundation
import Testing

@MainActor
struct OnboardingViewTests {
    @Test func nameCollectionPage_initialName_isEmptyWhenNoPartnership() {
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
        let state = AppState()
        let v = NameCollectionPage(state: state, onPair: { _ in }, onSolo: { _ in })
        #expect(v.initialName.isEmpty)
    }

    @Test func nameCollectionPage_initialName_prefillsFromPartnership() {
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
        let state = AppState(partnership: Partnership(partnerADisplayName: "Existing", pairingStatus: .active))
        let v = NameCollectionPage(state: state, onPair: { _ in }, onSolo: { _ in })
        #expect(v.initialName == "Existing")
    }

    @Test func nameCollectionPage_commit_writesToDisplayName_whenNoPartnership() {
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
        let state = AppState()
        let v = NameCollectionPage(state: state, onPair: { _ in }, onSolo: { _ in })
        v.commit("  Anish  ")
        #expect(state.displayName == "Anish")
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
    }

    @Test func nameCollectionPage_commit_writesToPartnership_whenItExists() {
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
        let p = Partnership(partnerADisplayName: "Old", pairingStatus: .active)
        let state = AppState(partnership: p)
        let v = NameCollectionPage(state: state, onPair: { _ in }, onSolo: { _ in })
        v.commit("  NewName  ")
        #expect(p.partnerADisplayName == "NewName")
        // displayName UserDefaults slot is NOT touched in this branch.
        #expect(state.displayName.isEmpty)
    }

    @Test func writeName_routesToDisplayName_viaOnPairClosurePath() {
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
        let state = AppState()
        // Simulate the closure path that OnboardingView's onPair closure invokes.
        NameCollectionPage.writeName("  Anish  ", to: state)
        #expect(state.displayName == "Anish")
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
    }

    @Test func writeName_routesToPartnership_viaOnSoloClosurePath() {
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
        let p = Partnership(partnerADisplayName: "Old", pairingStatus: .active)
        let state = AppState(partnership: p)
        // Simulate the closure path that OnboardingView's onSolo closure invokes.
        NameCollectionPage.writeName("  NewName  ", to: state)
        #expect(p.partnerADisplayName == "NewName")
        #expect(state.displayName.isEmpty)
    }
}
