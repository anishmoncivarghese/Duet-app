import CloudKit
import Foundation
import Testing
@testable import Duet

@MainActor
struct FindLocationRequestTests {
    // MARK: - Fake gateway

    final class FakeLocationGateway: LocationGateway, @unchecked Sendable {
        var partnerLocation: LocationEnv?
        private(set) var writeCount = 0
        private(set) var deleteCount = 0
        private(set) var lastRequest: LocationRequestEnv?
        private(set) var lastRequestKey: String?

        func saveMyLocation(_ env: LocationEnv, slotKey: String) async throws {}
        func fetchPartnerLocation(slotKey: String) async throws -> LocationEnv? { partnerLocation }
        func writeLocationRequest(_ env: LocationRequestEnv, requestKey: String) async throws {
            writeCount += 1; lastRequest = env; lastRequestKey = requestKey
        }
        func deleteLocationRequest(requestKey: String) async throws { deleteCount += 1 }
        func fetchLocationRequest(requestKey: String) async throws -> LocationRequestEnv? { nil }
        func ensureLocationRequestSubscription(requestKey: String) async throws {}
    }

    private func loc(_ updatedAt: Date) -> LocationEnv {
        LocationEnv(userRecordName: "partner", latitude: 1, longitude: 2, accuracy: 10,
                    updatedAt: updatedAt, batteryLevel: nil, isCharging: nil, sharingEnabled: true)
    }

    // MARK: - sharingEnabled decode

    @Test func sharingEnabledDefaultsTrueWhenFieldAbsent() {
        // Simulates an old CD_PartnerLocation record written before this field existed.
        let record = CKRecord(recordType: "CD_PartnerLocation", recordID: CKRecord.ID(recordName: "test-old"))
        record["userRecordName"] = "partner" as CKRecordValue
        record["latitude"] = 1.0 as CKRecordValue
        record["longitude"] = 2.0 as CKRecordValue
        record["accuracy"] = 10.0 as CKRecordValue
        record["updatedAt"] = Date() as CKRecordValue
        // sharingEnabled intentionally NOT set.
        let env = LiveLocationGateway.env(from: record)
        #expect(env?.sharingEnabled == true)
    }

    @Test func sharingEnabledRoundTripsExplicitFalse() {
        let record = CKRecord(recordType: "CD_PartnerLocation", recordID: CKRecord.ID(recordName: "test-off"))
        record["userRecordName"] = "partner" as CKRecordValue
        record["latitude"] = 1.0 as CKRecordValue
        record["longitude"] = 2.0 as CKRecordValue
        record["accuracy"] = 10.0 as CKRecordValue
        record["updatedAt"] = Date() as CKRecordValue
        record["sharingEnabled"] = 0 as CKRecordValue
        let env = LiveLocationGateway.env(from: record)
        #expect(env?.sharingEnabled == false)
    }

    // MARK: - Pure: request-key derivation

    @Test func requestKey_isMirrorOfSlot_forBothRoles() {
        // Partner A writes to the partner's (B) request slot; B writes to A's.
        #expect(FindCoordinator.requestKey(iAmPartnerA: true, zoneOwner: "owner1") == "duet-locreq-b-owner1")
        #expect(FindCoordinator.requestKey(iAmPartnerA: false, zoneOwner: "owner1") == "duet-locreq-a-owner1")
    }

    // MARK: - Pure: freshness

    @Test func isFresher_trueOnlyWhenStrictlyNewer() {
        let t0 = Date(timeIntervalSince1970: 1000)
        let t1 = Date(timeIntervalSince1970: 2000)
        #expect(FindCoordinator.isFresher(partnerUpdatedAt: t1, baseline: t0) == true)
        #expect(FindCoordinator.isFresher(partnerUpdatedAt: t0, baseline: t0) == false)
        #expect(FindCoordinator.isFresher(partnerUpdatedAt: t0, baseline: t1) == false)
        #expect(FindCoordinator.isFresher(partnerUpdatedAt: nil, baseline: t0) == false)
        #expect(FindCoordinator.isFresher(partnerUpdatedAt: t1, baseline: nil) == true)
    }

    // MARK: - State machine

    @Test func request_writesAndEntersRequesting() async {
        let c = FindCoordinator()
        let gw = FakeLocationGateway()
        c.configureForTesting(gateway: gw, partnerSlotKey: "duet-loc-b-o",
                              requestKeyForPartner: "duet-locreq-b-o", myUserRecordName: "me")
        await c.requestPartnerLocation()
        #expect(c.requestState == .requesting)
        #expect(gw.writeCount == 1)
        #expect(gw.lastRequestKey == "duet-locreq-b-o")
        #expect(gw.lastRequest?.requesterUserRecordName == "me")
        c.cancelLoops()
    }

    @Test func request_isDebouncedWhileInFlight() async {
        let c = FindCoordinator()
        let gw = FakeLocationGateway()
        c.configureForTesting(gateway: gw, partnerSlotKey: "s", requestKeyForPartner: "r", myUserRecordName: "me")
        c.requestState = .requesting     // simulate in-flight
        await c.requestPartnerLocation() // should be a no-op
        #expect(gw.writeCount == 0)
        c.cancelLoops()
    }

    @Test func request_noGatewayOrKeys_isNoOp() async {
        let c = FindCoordinator()  // not configured
        await c.requestPartnerLocation()
        #expect(c.requestState == .idle)
    }

    @Test func resetReturnsToIdle() async {
        let c = FindCoordinator()
        let gw = FakeLocationGateway()
        c.configureForTesting(gateway: gw, partnerSlotKey: "s", requestKeyForPartner: "r", myUserRecordName: "me")
        await c.requestPartnerLocation()
        c.resetRequestState()
        #expect(c.requestState == .idle)
    }
}
