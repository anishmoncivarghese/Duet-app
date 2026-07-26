import Foundation
import SwiftData
import Testing

@testable import Duet

@MainActor
struct AppStateTests {
    @Test func displayName_defaultsToEmptyString() {
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
        let state = AppState()
        #expect(state.displayName == "")
    }

    @Test func displayName_persistsAcrossInstances() {
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
        let state1 = AppState()
        state1.displayName = "Anish"
        let state2 = AppState()
        #expect(state2.displayName == "Anish")
        UserDefaults.standard.removeObject(forKey: "com.anishvarghese.Duet.displayName")
    }

    @Test func bootstrapCreatesSoloPartnership() throws {
        let container = try DataStack.makeContainer(inMemory: true)
        let ctx = container.mainContext
        AppState.ensurePartnership(in: ctx)
        let all = try ctx.fetch(FetchDescriptor<Partnership>())
        #expect(all.count == 1)
        #expect(all.first?.pairingStatus == .solo)
    }

    @Test func bootstrapIsIdempotent() throws {
        let container = try DataStack.makeContainer(inMemory: true)
        let ctx = container.mainContext
        AppState.ensurePartnership(in: ctx)
        AppState.ensurePartnership(in: ctx)
        let all = try ctx.fetch(FetchDescriptor<Partnership>())
        #expect(all.count == 1)
    }

    @Test func isSoloReflectsPairingStatus() throws {
        let container = try DataStack.makeContainer(inMemory: true)
        let ctx = container.mainContext
        let soloPartnership = Partnership(pairingStatus: .solo)
        ctx.insert(soloPartnership)
        try ctx.save()
        #expect(soloPartnership.pairingStatus == .solo)

        let activePartnership = Partnership(pairingStatus: .active)
        #expect(activePartnership.pairingStatus == .active)
    }

    @Test func ensurePartnership_withName_setsPartnerADisplayName() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        AppState.ensurePartnership(in: ctx, displayName: "Anish")
        let fetched = try ctx.fetch(FetchDescriptor<Partnership>())
        #expect(fetched.count == 1)
        #expect(fetched.first?.partnerADisplayName == "Anish")
        #expect(fetched.first?.pairingStatus == .solo)
    }

    @Test func ensurePartnership_withEmptyName_leavesPartnerADisplayNameNil() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        AppState.ensurePartnership(in: ctx, displayName: "")
        let fetched = try ctx.fetch(FetchDescriptor<Partnership>())
        #expect(fetched.first?.partnerADisplayName == nil)
    }

    @Test func ensurePartnership_isIdempotent_whenPartnershipExists() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let pre = Partnership(partnerADisplayName: "OldName", pairingStatus: .active)
        ctx.insert(pre); try ctx.save()
        AppState.ensurePartnership(in: ctx, displayName: "NewName")
        let fetched = try ctx.fetch(FetchDescriptor<Partnership>())
        #expect(fetched.count == 1)
        // Active partnership: name preserved (don't clobber paired data).
        #expect(fetched.first?.partnerADisplayName == "OldName")
    }

    @Test func ensurePartnership_refreshesNameWhenSoloAndDisplayNameProvided() throws {
        // Simulates the rehydrate-from-CloudKit scenario: a stale Partnership exists
        // (e.g., cached from a previous build's Edit-name save) and the user typed a
        // new name in onboarding. Current intent should win over stale data.
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let pre = Partnership(partnerADisplayName: "Anis", pairingStatus: .solo)
        ctx.insert(pre); try ctx.save()
        AppState.ensurePartnership(in: ctx, displayName: "Anish")
        let fetched = try ctx.fetch(FetchDescriptor<Partnership>())
        #expect(fetched.count == 1)
        #expect(fetched.first?.partnerADisplayName == "Anish")
    }

    @Test func ensurePartnership_doesNotClobberWhenDisplayNameIsEmpty() throws {
        // If the user's onboarding flow took the partnership-direct path (writeName
        // wrote to partnership.partnerADisplayName), state.displayName is empty.
        // ensurePartnership shouldn't then clobber the just-written name.
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let pre = Partnership(partnerADisplayName: "Anish", pairingStatus: .solo)
        ctx.insert(pre); try ctx.save()
        AppState.ensurePartnership(in: ctx, displayName: "")
        let fetched = try ctx.fetch(FetchDescriptor<Partnership>())
        #expect(fetched.first?.partnerADisplayName == "Anish")
    }

    @Test func ensurePartnership_refreshesNameWhenUnpaired() throws {
        // After unpair-permanently, pairingStatus is .solo with retained name.
        // User may go through onboarding again on this same Partnership;
        // their new typed name should win.
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let pre = Partnership(partnerADisplayName: "OldName", pairingStatus: .unpaired)
        ctx.insert(pre); try ctx.save()
        AppState.ensurePartnership(in: ctx, displayName: "NewName")
        let fetched = try ctx.fetch(FetchDescriptor<Partnership>())
        // Unpaired (not .active) → refresh applies.
        #expect(fetched.first?.partnerADisplayName == "NewName")
    }

    // MARK: - pairingDisplayState (launch "unpaired flash" fix)

    private static let onboardingKey = "com.anishvarghese.Duet.hasCompletedOnboarding"
    private func onboarded(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: Self.onboardingKey)
    }

    @Test func displayState_onboardingIncomplete_isOnboarding() {
        onboarded(false); PartnershipSnapshot.clear()
        #expect(AppState().pairingDisplayState == .onboarding)
        onboarded(true)
    }

    @Test func displayState_freshInstall_noSnapshot_noPartnership_isSolo() {
        onboarded(true); PartnershipSnapshot.clear()
        let s = AppState(partnership: nil)
        #expect(s.wasPairedAtLaunch == false)
        #expect(s.pairingDisplayState == .solo)
        #expect(s.shouldShowPairedUI == false)
    }

    @Test func displayState_wasPaired_snapshotPresent_partnershipNil_isPaired() {
        // The core first-frames / offline case: row not fetched yet, snapshot says paired.
        onboarded(true)
        PartnershipSnapshot.save(Partnership(pairingStatus: .active))
        let s = AppState(partnership: nil)
        #expect(s.wasPairedAtLaunch == true)
        #expect(s.pairingDisplayState == .paired)
        #expect(s.shouldShowPairedUI == true)
        PartnershipSnapshot.clear()
    }

    @Test func displayState_activePartnership_isPaired() {
        onboarded(true); PartnershipSnapshot.clear()
        #expect(AppState(partnership: Partnership(pairingStatus: .active)).pairingDisplayState == .paired)
    }

    @Test func displayState_pendingAndMigrating_arePaired() {
        onboarded(true); PartnershipSnapshot.clear()
        #expect(AppState(partnership: Partnership(pairingStatus: .pending)).pairingDisplayState == .paired)
        #expect(AppState(partnership: Partnership(pairingStatus: .migrating)).pairingDisplayState == .paired)
    }

    @Test func displayState_soloPartnership_isSolo() {
        onboarded(true); PartnershipSnapshot.clear()
        #expect(AppState(partnership: Partnership(pairingStatus: .solo)).pairingDisplayState == .solo)
    }

    @Test func displayState_unpairedPartnership_isUnpaired() {
        onboarded(true); PartnershipSnapshot.clear()
        let s = AppState(partnership: Partnership(pairingStatus: .unpaired))
        #expect(s.pairingDisplayState == .unpaired)
        #expect(s.shouldShowPairedUI == false)
    }

    @Test func displayState_loadedUnpairedTrumpsStaleSnapshot() {
        // A loaded local status takes precedence over the optimistic snapshot:
        // an explicit local unpair must win even if the snapshot still says paired.
        onboarded(true)
        PartnershipSnapshot.save(Partnership(pairingStatus: .active))
        #expect(AppState(partnership: Partnership(pairingStatus: .unpaired)).pairingDisplayState == .unpaired)
        PartnershipSnapshot.clear()
    }
}
