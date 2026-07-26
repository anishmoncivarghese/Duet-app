import Foundation
import Testing
@testable import Duet

struct FindPartnerDisplayHelperTests {
    private func loc(sharingEnabled: Bool) -> LocationEnv {
        LocationEnv(userRecordName: "partner", latitude: 1, longitude: 2, accuracy: 10,
                    updatedAt: Date(), batteryLevel: nil, isCharging: nil,
                    sharingEnabled: sharingEnabled)
    }

    @Test func noRecordYetIsSearching() {
        #expect(FindPartnerDisplayHelper.state(for: nil) == .searching)
    }

    @Test func sharingOffIsSharingOff() {
        #expect(FindPartnerDisplayHelper.state(for: loc(sharingEnabled: false)) == .sharingOff)
    }

    @Test func sharingOnShowsLocation() {
        let env = loc(sharingEnabled: true)
        #expect(FindPartnerDisplayHelper.state(for: env) == .showingLocation(env))
    }
}
