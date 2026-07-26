@testable import Duet
import CloudKit
import Foundation
import Testing

struct GatewayContractTests {
    @Test func ensureSharedZoneIsIdempotent() async throws {
        let gw = InMemoryCloudKitGateway()
        let id1 = try await gw.ensureSharedZone()
        let id2 = try await gw.ensureSharedZone()
        #expect(id1 == id2)
    }

    @Test func publishManualCodeIsRetrievable() async throws {
        let gw = InMemoryCloudKitGateway()
        let entry = ManualCodeEntry(
            code: "ABC123DEF",
            shareURL: URL(string: "https://www.icloud.com/share/x")!,
            createdAt: Date(),
            expiresAt: Date().addingTimeInterval(600)
        )
        try await gw.publishManualCode(entry)
        let url = try await gw.resolveManualCode("ABC123DEF")
        #expect(url == entry.shareURL)
    }

    @Test func resolveThrowsWhenExpired() async throws {
        let gw = InMemoryCloudKitGateway()
        let past = Date().addingTimeInterval(-1)
        let entry = ManualCodeEntry(
            code: "X", shareURL: URL(string: "https://x")!,
            createdAt: past.addingTimeInterval(-600), expiresAt: past
        )
        try await gw.publishManualCode(entry)
        await #expect(throws: GatewayError.manualCodeExpired) {
            _ = try await gw.resolveManualCode("X")
        }
    }

    @Test func resolveThrowsWhenNotFound() async throws {
        let gw = InMemoryCloudKitGateway()
        await #expect(throws: GatewayError.manualCodeNotFound) {
            _ = try await gw.resolveManualCode("NOPE")
        }
    }

    @Test func enqueuedErrorsFireOnceThenClear() async throws {
        let gw = InMemoryCloudKitGateway()
        await gw.enqueueEnsureZoneError(.wrapped(code: .zoneBusy, description: "busy"))
        await #expect(throws: GatewayError.self) {
            _ = try await gw.ensureSharedZone()
        }
        // Second call should succeed
        _ = try await gw.ensureSharedZone()
    }

    @Test func deleteManualCodeIsIdempotent() async throws {
        let gw = InMemoryCloudKitGateway()
        try await gw.deleteManualCode("DOES_NOT_EXIST")
        try await gw.deleteManualCode("DOES_NOT_EXIST")
    }

    @Test func writeMyDisplayNamePopulatesSnapshot() async throws {
        let gw = InMemoryCloudKitGateway()
        try await gw.writeMyDisplayName("Anish", asPartnerA: true)
        let snap = try await gw.fetchSharedPartnershipSnapshot()
        #expect(snap?.partnerADisplayName == "Anish")
    }
}
