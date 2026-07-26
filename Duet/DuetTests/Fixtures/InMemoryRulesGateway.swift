// Duet/DuetTests/Fixtures/InMemoryRulesGateway.swift
@testable import Duet
import CloudKit
import Foundation

actor InMemoryRulesGateway: RulesGateway {
    private(set) var rules: [UUID: RuleEnvelope] = [:]
    private(set) var versions: [UUID: RuleVersionEnvelope] = [:]
    private(set) var deletedRuleIDs: [UUID] = []
    private(set) var subscriptionEnsured = false

    // One-shot error injection
    var saveRuleError: RulesGatewayError?
    var saveVersionError: RulesGatewayError?
    var serverRecordChangedVersion: RuleVersionEnvelope?  // inject to simulate race

    func saveRule(_ env: RuleEnvelope) async throws {
        if let e = saveRuleError { saveRuleError = nil; throw e }
        rules[env.id] = env
    }

    func saveVersion(_ env: RuleVersionEnvelope) async throws {
        if let clash = serverRecordChangedVersion {
            serverRecordChangedVersion = nil
            throw RulesGatewayError.serverRecordChanged(latestVersion: clash)
        }
        if let e = saveVersionError { saveVersionError = nil; throw e }
        versions[env.id] = env
    }

    func saveVersionsAtomically(_ envs: [RuleVersionEnvelope]) async throws {
        if let e = saveVersionError { saveVersionError = nil; throw e }
        for env in envs { versions[env.id] = env }
    }

    func deleteRule(id: UUID) async throws {
        rules.removeValue(forKey: id)
        deletedRuleIDs.append(id)
    }

    var fetchChangesError: RulesGatewayError?
    private(set) var fetchChangesCallCount = 0
    private(set) var fetchChangesTokens: [Data?] = []

    func fetchChanges(since: Data?) async throws -> RulesZoneChanges {
        fetchChangesCallCount += 1
        fetchChangesTokens.append(since)
        if let e = fetchChangesError { fetchChangesError = nil; throw e }
        return RulesZoneChanges(
            rules: Array(rules.values),
            versions: Array(versions.values),
            newToken: nil
        )
    }

    func fetchVersion(id: UUID) async throws -> RuleVersionEnvelope? { versions[id] }

    func ensureVersionSubscription() async throws {
        subscriptionEnsured = true
    }

    func setServerRecordChangedVersion(_ env: RuleVersionEnvelope?) {
        serverRecordChangedVersion = env
    }

    func setFetchChangesError(_ error: RulesGatewayError?) {
        fetchChangesError = error
    }

    // MARK: — Test seed helpers

    func seedRule(_ env: RuleEnvelope) {
        rules[env.id] = env
    }

    func seedVersion(_ env: RuleVersionEnvelope) {
        versions[env.id] = env
    }
}
