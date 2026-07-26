import Testing

@testable import Duet

struct RootRoutingTests {
    @Test func onboardingShownFirst() {
        #expect(RootRoute.decide(hasCompletedOnboarding: false, iCloud: .ready, hasPartnership: true) == .onboarding)
    }

    @Test func iCloudGateAfterOnboardingIfNotReady() {
        #expect(RootRoute.decide(hasCompletedOnboarding: true, iCloud: .notSignedIn, hasPartnership: true) == .iCloudGate(.notSignedIn))
        #expect(RootRoute.decide(hasCompletedOnboarding: true, iCloud: .driveDisabled, hasPartnership: true) == .iCloudGate(.driveDisabled))
    }

    @Test func bootstrapWhenReadyButNoPartnership() {
        #expect(RootRoute.decide(hasCompletedOnboarding: true, iCloud: .ready, hasPartnership: false) == .bootstrapping)
    }

    @Test func tabBarWhenReadyAndBootstrapped() {
        #expect(RootRoute.decide(hasCompletedOnboarding: true, iCloud: .ready, hasPartnership: true) == .tabs)
    }
}
