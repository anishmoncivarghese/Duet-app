@testable import Duet
import CryptoKit
import Foundation
import SwiftData
import Testing

@MainActor
struct PartnershipSnapshotPatchTests {
    private func freshContext() throws -> ModelContext {
        PartnershipSnapshot.clear()   // snapshot lives in UserDefaults — reset between tests
        return try makePairingContext()
    }

    @Test func patchFillsOnlyEmptyFields() throws {
        let ctx = try freshContext()
        let p = Partnership()
        p.pairingStatusRaw = PairingStatus.active.rawValue
        p.myPublicKey = Data([1, 2, 3])
        p.iAmPartnerA = false
        p.partnerZoneOwnerName = ""
        p.partnerPublicKey = nil
        p.partnerADisplayName = nil
        ctx.insert(p); try ctx.save()
        let snap = PartnershipSnapshot(
            pairingStatusRaw: PairingStatus.active.rawValue, myPublicKey: Data([1, 2, 3]),
            partnerPublicKey: Data([9, 9]), iAmPartnerA: false, partnerZoneOwnerName: "ownerXYZ",
            pendingHandshakeKey: "", partnerADisplayName: "Anish", partnerBDisplayName: "Teenu",
            weekStartsOnRaw: Weekday.monday.rawValue)
        let patched = snap.patchMissingFields(into: p, context: ctx)
        #expect(patched == true)
        #expect(p.partnerZoneOwnerName == "ownerXYZ")
        #expect(p.partnerPublicKey == Data([9, 9]))
        #expect(p.partnerADisplayName == "Anish")
        #expect(p.myPublicKey == Data([1, 2, 3]))
    }

    @Test func patchDoesNothingWhenComplete() throws {
        let ctx = try freshContext()
        let p = Partnership()
        p.pairingStatusRaw = PairingStatus.active.rawValue
        p.myPublicKey = Data([1]); p.partnerPublicKey = Data([2])
        p.partnerZoneOwnerName = "owner"; p.partnerADisplayName = "A"; p.partnerBDisplayName = "B"
        ctx.insert(p); try ctx.save()
        let snap = PartnershipSnapshot(
            pairingStatusRaw: PairingStatus.active.rawValue, myPublicKey: Data([1]),
            partnerPublicKey: Data([99]), iAmPartnerA: true, partnerZoneOwnerName: "other",
            pendingHandshakeKey: "", partnerADisplayName: "X", partnerBDisplayName: "Y",
            weekStartsOnRaw: Weekday.monday.rawValue)
        #expect(snap.patchMissingFields(into: p, context: ctx) == false)
        #expect(p.partnerPublicKey == Data([2]))
        #expect(p.partnerZoneOwnerName == "owner")
    }
}

@MainActor
struct PairingHealthServiceTests {
    private func freshContext() throws -> ModelContext {
        PartnershipSnapshot.clear()
        return try makePairingContext()
    }

    @Test func noPartnershipAndNoSnapshot_isNotPaired() throws {
        let ctx = try freshContext()
        let r = PairingHealthService.runLocalChecks(context: ctx, keychain: FakeKeychain())
        #expect(r == .notPaired)
    }

    @Test func healsMyPublicKeyFromKeychain() throws {
        let ctx = try freshContext()
        let priv = Curve25519.KeyAgreement.PrivateKey()
        let p = Partnership()
        p.pairingStatusRaw = PairingStatus.active.rawValue
        p.myPublicKey = Data()
        p.partnerPublicKey = Data([7])
        ctx.insert(p); try ctx.save()
        let r = PairingHealthService.runLocalChecks(context: ctx, keychain: FakeKeychain(privateKey: priv))
        #expect(r == .healthy)
        let fetched = try ctx.fetch(FetchDescriptor<Partnership>()).first
        #expect(fetched?.myPublicKey == priv.publicKey.rawRepresentation)
    }

    @Test func restoresPartnerFieldsFromSnapshotThenHealthy() throws {
        let ctx = try freshContext()
        let priv = Curve25519.KeyAgreement.PrivateKey()
        let p = Partnership()
        p.pairingStatusRaw = PairingStatus.active.rawValue
        p.myPublicKey = priv.publicKey.rawRepresentation
        p.partnerPublicKey = nil; p.partnerZoneOwnerName = ""
        ctx.insert(p); try ctx.save()
        PartnershipSnapshot(
            pairingStatusRaw: PairingStatus.active.rawValue, myPublicKey: p.myPublicKey,
            partnerPublicKey: Data([5]), iAmPartnerA: true, partnerZoneOwnerName: "owner",
            pendingHandshakeKey: "", partnerADisplayName: "A", partnerBDisplayName: "B",
            weekStartsOnRaw: Weekday.monday.rawValue
        ).saveRaw()
        let r = PairingHealthService.runLocalChecks(context: ctx, keychain: FakeKeychain(privateKey: priv))
        #expect(r == .healthy)
        let fetched = try ctx.fetch(FetchDescriptor<Partnership>()).first
        #expect(fetched?.partnerPublicKey == Data([5]))
        #expect(fetched?.partnerZoneOwnerName == "owner")
    }

    @Test func partnerKeyUnrecoverableLocally_needsCloud() throws {
        let ctx = try freshContext()
        let priv = Curve25519.KeyAgreement.PrivateKey()
        let p = Partnership()
        p.pairingStatusRaw = PairingStatus.active.rawValue
        p.myPublicKey = priv.publicKey.rawRepresentation
        p.partnerPublicKey = nil; p.partnerZoneOwnerName = ""
        ctx.insert(p); try ctx.save()
        let r = PairingHealthService.runLocalChecks(context: ctx, keychain: FakeKeychain(privateKey: priv))
        #expect(r == .incompleteNeedsCloud)
    }

    @Test func noKeychainKey_needsCloud() throws {
        let ctx = try freshContext()
        let p = Partnership()
        p.pairingStatusRaw = PairingStatus.active.rawValue
        p.myPublicKey = Data(); p.partnerPublicKey = Data([1])
        ctx.insert(p); try ctx.save()
        let r = PairingHealthService.runLocalChecks(context: ctx, keychain: FakeKeychain(privateKey: nil))
        #expect(r == .incompleteNeedsCloud)
    }
}
