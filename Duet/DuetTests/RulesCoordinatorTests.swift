// Duet/DuetTests/RulesCoordinatorTests.swift
@testable import Duet
import CryptoKit
import Foundation
import SwiftData
import Testing

@MainActor
struct RulesCoordinatorTests {

    private func makeCoordinator() throws -> (RulesCoordinator, ModelContext, InMemoryRulesGateway) {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: Rule.self, RuleVersion.self, Thread.self,
            Partnership.self, Message.self, Memory.self, Reaction.self,
            configurations: config
        )
        let ctx = container.mainContext
        let partnership = Partnership()
        partnership.pairingStatusRaw = PairingStatus.active.rawValue
        let myPriv = Curve25519.KeyAgreement.PrivateKey()
        let partnerPriv = Curve25519.KeyAgreement.PrivateKey()
        partnership.myPublicKey = myPriv.publicKey.rawRepresentation
        partnership.partnerPublicKey = partnerPriv.publicKey.rawRepresentation
        ctx.insert(partnership)
        try ctx.save()
        let keychain = InMemoryKeychain()
        try keychain.setPrivateKey(myPriv)
        let gateway = InMemoryRulesGateway()
        let session = MessageCryptoSession(
            myPrivateKey: myPriv,
            partnerPublicKey: partnerPriv.publicKey,
            partnershipID: partnership.id,
            keychain: keychain
        )
        let coord = RulesCoordinator(
            partnership: partnership,
            myUserRecordName: "_alice",
            myDisplayName: "Alice",
            modelContext: ctx,
            gateway: gateway,
            cryptoSession: session
        )
        return (coord, ctx, gateway)
    }

    @Test func createRuleCreatesActiveVersionImmediately() async throws {
        let (coord, ctx, gw) = try makeCoordinator()
        let rule = try await coord.createRule(body: "No phones at dinner", tag: .communication)
        #expect(rule.tagRaw == RuleTag.communication.rawValue)
        #expect(rule.versions?.count == 1)
        #expect(rule.versions?.first?.stateRaw == RuleVersionState.active.rawValue)
        let rules = try ctx.fetch(FetchDescriptor<Rule>())
        #expect(rules.count == 1)
        let versions = try ctx.fetch(FetchDescriptor<RuleVersion>())
        #expect(versions.count == 1)
        let savedRules = await gw.rules
        #expect(savedRules[rule.id] != nil)
        let savedVersions = await gw.versions
        let firstVersionID = rule.versions?.first?.id
        #expect(firstVersionID != nil)
        if let vid = firstVersionID {
            #expect(savedVersions[vid] != nil)
        }
    }

    @Test func createRuleEncryptsBody() async throws {
        let (coord, _, _) = try makeCoordinator()
        let rule = try await coord.createRule(body: "Secret rule text", tag: .intimacy)
        let version = rule.versions!.first!
        #expect(!version.ciphertext.isEmpty)
        let decrypted = coord.decryptedBody(for: version)
        #expect(decrypted == "Secret rule text")
    }

    @Test func descriptionRoundTrips() async throws {
        let (coord, _, _) = try makeCoordinator()
        let rule = try await coord.createRule(
            body: "Never go to bed angry", description: "Talk it out first", tag: .conflict
        )
        let version = rule.versions!.first!
        #expect(coord.decryptedBody(for: version) == "Never go to bed angry")
        #expect(coord.decryptedDescription(for: version) == "Talk it out first")
    }

    @Test func blankDescriptionDecodesAsNil() async throws {
        let (coord, _, _) = try makeCoordinator()
        let rule = try await coord.createRule(body: "Body only", description: "   ", tag: .misc)
        let version = rule.versions!.first!
        #expect(coord.decryptedBody(for: version) == "Body only")
        #expect(coord.decryptedDescription(for: version) == nil)
    }

    @Test func editUpdatesDescription() async throws {
        let (coord, _, _) = try makeCoordinator()
        let rule = try await coord.createRule(body: "Original", description: "old", tag: .communication)
        let newVersion = try await coord.editRule(
            rule, newBody: "Updated", newDescription: "new", newTag: .communication
        )
        #expect(coord.decryptedBody(for: newVersion) == "Updated")
        #expect(coord.decryptedDescription(for: newVersion) == "new")
    }

    @Test func legacyRawStringBodyStillDecodes() async throws {
        // Build the stack inline so a legacy-sealed version (raw string plaintext, as
        // pre-description builds wrote) shares the same key as the coordinator decoding it.
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: Rule.self, RuleVersion.self, Thread.self,
            Partnership.self, Message.self, Memory.self, Reaction.self,
            configurations: config
        )
        let ctx = container.mainContext
        let partnership = Partnership()
        partnership.pairingStatusRaw = PairingStatus.active.rawValue
        let myPriv = Curve25519.KeyAgreement.PrivateKey()
        let partnerPriv = Curve25519.KeyAgreement.PrivateKey()
        partnership.myPublicKey = myPriv.publicKey.rawRepresentation
        partnership.partnerPublicKey = partnerPriv.publicKey.rawRepresentation
        ctx.insert(partnership); try ctx.save()
        let keychain = InMemoryKeychain()
        try keychain.setPrivateKey(myPriv)
        let session = MessageCryptoSession(
            myPrivateKey: myPriv, partnerPublicKey: partnerPriv.publicKey,
            partnershipID: partnership.id, keychain: keychain
        )
        let coord = RulesCoordinator(
            partnership: partnership, myUserRecordName: "_alice", myDisplayName: "Alice",
            modelContext: ctx, gateway: InMemoryRulesGateway(), cryptoSession: session
        )
        // Pre-description rules sealed the raw body string with no JSON wrapper.
        let (ct, nonce) = try session.seal(Data("Old style rule".utf8))
        let version = RuleVersion(
            ruleID: UUID(), ruleTagRaw: RuleTag.misc.rawValue,
            stateRaw: RuleVersionState.active.rawValue, ciphertext: ct, nonce: nonce
        )
        #expect(coord.decryptedBody(for: version) == "Old style rule")
        #expect(coord.decryptedDescription(for: version) == nil)
    }

    @Test func createRuleThrowsWhenPartnerKeyUnavailable() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let partnership = try ctx.fetch(FetchDescriptor<Partnership>()).first!
        partnership.partnerPublicKey = nil
        try ctx.save()
        coord.refreshPartnerKey()
        await #expect(throws: RulesError.partnerKeyUnavailable) {
            _ = try await coord.createRule(body: "test", tag: .misc)
        }
    }

    @Test func editRuleCreatesNewActiveVersion() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let rule = try await coord.createRule(body: "Original body", tag: .communication)
        let newVersion = try await coord.editRule(rule, newBody: "Updated body", newTag: .chores)
        #expect(newVersion.stateRaw == RuleVersionState.active.rawValue)
        #expect(rule.tagRaw == RuleTag.chores.rawValue)
        let decrypted = coord.decryptedBody(for: newVersion)
        #expect(decrypted == "Updated body")
        let versions = try ctx.fetch(FetchDescriptor<RuleVersion>())
        #expect(versions.count == 2)
    }

    @Test func editRuleMarksOldVersionSuperseded() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let rule = try await coord.createRule(body: "Original", tag: .communication)
        guard let originalVersion = rule.versions?.first else {
            Issue.record("createRule stub did not set versions")
            return
        }
        _ = try await coord.editRule(rule, newBody: "Updated", newTag: .communication)
        let versions = try ctx.fetch(FetchDescriptor<RuleVersion>())
        let original = versions.first { $0.id == originalVersion.id }!
        #expect(original.stateRaw == RuleVersionState.superseded.rawValue)
        #expect(original.supersededByVersionID != nil)
    }

    @Test func editRuleThrowsWhenPartnerKeyUnavailable() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let rule = try await coord.createRule(body: "Original", tag: .misc)
        let partnership = try ctx.fetch(FetchDescriptor<Partnership>()).first!
        partnership.partnerPublicKey = nil
        try ctx.save()
        coord.refreshPartnerKey()
        await #expect(throws: RulesError.partnerKeyUnavailable) {
            _ = try await coord.editRule(rule, newBody: "New", newTag: .misc)
        }
    }

    @Test func deleteRuleSetsDeletedAt() async throws {
        let (coord, _, _) = try makeCoordinator()
        let rule = try await coord.createRule(body: "To delete", tag: .misc)
        #expect(rule.deletedAt == nil)
        try await coord.deleteRule(rule)
        #expect(rule.deletedAt != nil)
    }

    @Test func deleteRuleSavesToGateway() async throws {
        let (coord, _, gw) = try makeCoordinator()
        let rule = try await coord.createRule(body: "To delete", tag: .misc)
        try await coord.deleteRule(rule)
        let savedRules = await gw.rules
        #expect(savedRules[rule.id]?.deletedAt != nil)
    }

    @Test func undeleteRestoresRule() async throws {
        let (coord, _, _) = try makeCoordinator()
        let rule = try await coord.createRule(body: "Recover me", tag: .misc)
        try await coord.deleteRule(rule)
        try await coord.undelete(rule)
        #expect(rule.deletedAt == nil)
    }

    @Test func handleIncomingZoneChangeUpsertsRules() async throws {
        let (coord, ctx, gw) = try makeCoordinator()
        let partnerRuleID = UUID()
        let partnerVersionID = UUID()
        let myPriv = Curve25519.KeyAgreement.PrivateKey()
        let partnerPriv = Curve25519.KeyAgreement.PrivateKey()
        let partnership = try ctx.fetch(FetchDescriptor<Partnership>()).first!
        let keychain = InMemoryKeychain()
        try keychain.setPrivateKey(myPriv)
        let session = MessageCryptoSession(
            myPrivateKey: myPriv,
            partnerPublicKey: partnerPriv.publicKey,
            partnershipID: partnership.id,
            keychain: keychain
        )
        let (ct, nonce) = try session.seal("Eat together daily".data(using: .utf8)!)
        await gw.seedRule(RuleEnvelope(
            id: partnerRuleID, tagRaw: RuleTag.communication.rawValue,
            createdAt: Date(), createdByUserRecordName: "_bob", deletedAt: nil
        ))
        await gw.seedVersion(RuleVersionEnvelope(
            id: partnerVersionID, ruleID: partnerRuleID,
            ruleTagRaw: RuleTag.communication.rawValue,
            stateRaw: RuleVersionState.active.rawValue,
            ciphertext: ct, nonce: nonce,
            rejectionReasonCiphertext: nil, rejectionReasonNonce: nil,
            proposedAt: Date(),
            proposedByUserRecordName: "_bob", proposedByDisplayName: "Bob",
            decidedAt: nil, decidedByUserRecordName: nil, decidedByDisplayName: nil,
            counteredByVersionID: nil, supersededByVersionID: nil,
            isDeletionRequest: false, etag: nil
        ))
        await coord.handleIncomingZoneChange()
        let rules = try ctx.fetch(FetchDescriptor<Rule>())
        #expect(rules.count == 1)
        #expect(rules.first?.id == partnerRuleID)
        let versions = try ctx.fetch(FetchDescriptor<RuleVersion>())
        #expect(versions.count == 1)
        #expect(versions.first?.stateRaw == RuleVersionState.active.rawValue)
    }
}
