// Duet/DuetTests/RulesGatewayContractTests.swift
@testable import Duet
import CloudKit
import Foundation
import Testing

@MainActor
struct RulesGatewayContractTests {

    private func makeGateway() -> InMemoryRulesGateway { InMemoryRulesGateway() }

    private func ruleEnv(id: UUID = UUID()) -> RuleEnvelope {
        RuleEnvelope(
            id: id, tagRaw: RuleTag.chores.rawValue,
            createdAt: Date(), createdByUserRecordName: "_alice", deletedAt: nil
        )
    }

    private func versionEnv(ruleID: UUID = UUID(), id: UUID = UUID()) -> RuleVersionEnvelope {
        RuleVersionEnvelope(
            id: id, ruleID: ruleID, ruleTagRaw: RuleTag.chores.rawValue,
            stateRaw: RuleVersionState.active.rawValue,
            ciphertext: Data([1, 2, 3]), nonce: Data([4, 5, 6]),
            rejectionReasonCiphertext: nil, rejectionReasonNonce: nil,
            proposedAt: Date(), proposedByUserRecordName: "_alice",
            proposedByDisplayName: "Alice",
            decidedAt: nil, decidedByUserRecordName: nil, decidedByDisplayName: nil,
            counteredByVersionID: nil, supersededByVersionID: nil,
            isDeletionRequest: false, etag: "etag-1"
        )
    }

    @Test func saveRuleThenFetchReturnsIt() async throws {
        let gw = makeGateway()
        let env = ruleEnv()
        try await gw.saveRule(env)
        let changes = try await gw.fetchChanges(since: nil)
        #expect(changes.rules.count == 1)
        #expect(changes.rules.first?.id == env.id)
    }

    @Test func saveVersionThenFetchReturnsIt() async throws {
        let gw = makeGateway()
        let env = versionEnv()
        try await gw.saveVersion(env)
        let changes = try await gw.fetchChanges(since: nil)
        #expect(changes.versions.count == 1)
        #expect(changes.versions.first?.id == env.id)
    }

    @Test func saveVersionsAtomicallySavesAll() async throws {
        let gw = makeGateway()
        let ruleID = UUID()
        let v1 = versionEnv(ruleID: ruleID)
        let v2 = versionEnv(ruleID: ruleID)
        try await gw.saveVersionsAtomically([v1, v2])
        let changes = try await gw.fetchChanges(since: nil)
        #expect(changes.versions.count == 2)
    }

    @Test func deleteRuleRemovesIt() async throws {
        let gw = makeGateway()
        let env = ruleEnv()
        try await gw.saveRule(env)
        try await gw.deleteRule(id: env.id)
        let changes = try await gw.fetchChanges(since: nil)
        #expect(changes.rules.isEmpty)
        let deleted = await gw.deletedRuleIDs
        #expect(deleted.contains(env.id))
    }

    @Test func serverRecordChangedErrorSurfaces() async throws {
        let gw = makeGateway()
        let clash = versionEnv()
        await gw.setServerRecordChangedVersion(clash)
        let env = versionEnv()
        do {
            try await gw.saveVersion(env)
            Issue.record("Expected serverRecordChanged error")
        } catch RulesGatewayError.serverRecordChanged(let latest) {
            #expect(latest?.id == clash.id)
        }
    }

    @Test func ensureSubscriptionSetsFlag() async throws {
        let gw = makeGateway()
        try await gw.ensureVersionSubscription()
        let ensured = await gw.subscriptionEnsured
        #expect(ensured)
    }
}
