// Duet/Duet/Features/Rules/Services/RulesCoordinator.swift
import CloudKit
import CryptoKit
import Foundation
import OSLog
import SwiftData

@MainActor
@Observable
final class RulesCoordinator {
    private let partnership: Partnership
    private let myUserRecordName: String
    private let myDisplayName: String
    private let modelContext: ModelContext
    private let gateway: RulesGateway
    private let cryptoSession: MessageCryptoSession
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "rules")

    private(set) var partnerKeyAvailable: Bool
    var myUserRecordNamePublic: String { myUserRecordName }

    init(
        partnership: Partnership,
        myUserRecordName: String,
        myDisplayName: String,
        modelContext: ModelContext,
        gateway: RulesGateway,
        cryptoSession: MessageCryptoSession
    ) {
        self.partnership = partnership
        self.myUserRecordName = myUserRecordName
        self.myDisplayName = myDisplayName
        self.modelContext = modelContext
        self.gateway = gateway
        self.cryptoSession = cryptoSession
        self.partnerKeyAvailable = partnership.partnerPublicKey != nil
    }

    func refreshPartnerKey() {
        partnerKeyAvailable = partnership.partnerPublicKey != nil
    }

    // MARK: — Create / edit / delete (immediate, no approval)

    func createRule(body: String, description: String? = nil, tag: RuleTag) async throws -> Rule {
        guard partnerKeyAvailable else { throw RulesError.partnerKeyUnavailable }
        let (ciphertext, nonce) = try sealRuleContent(body: body, description: description)
        let rule = Rule(tag: tag, createdByUserRecordName: myUserRecordName)
        let version = RuleVersion(
            ruleID: rule.id,
            ruleTagRaw: rule.tagRaw,
            stateRaw: RuleVersionState.active.rawValue,
            ciphertext: ciphertext,
            nonce: nonce,
            proposedAt: Date(),
            proposedByUserRecordName: myUserRecordName,
            proposedByDisplayName: myDisplayName
        )
        modelContext.insert(rule)
        modelContext.insert(version)
        if rule.versions == nil { rule.versions = [] }
        rule.versions?.append(version)
        try modelContext.save()
        try await gateway.saveRule(RuleEnvelope(
            id: rule.id, tagRaw: rule.tagRaw,
            createdAt: rule.createdAt,
            createdByUserRecordName: rule.createdByUserRecordName,
            deletedAt: nil
        ))
        try await gateway.saveVersion(versionEnvelope(for: version))
        return rule
    }

    func editRule(_ rule: Rule, newBody: String, newDescription: String? = nil, newTag: RuleTag) async throws -> RuleVersion {
        guard partnerKeyAvailable else { throw RulesError.partnerKeyUnavailable }
        let (ct, nonce) = try sealRuleContent(body: newBody, description: newDescription)
        rule.tagRaw = newTag.rawValue
        let newVersion = RuleVersion(
            ruleID: rule.id,
            ruleTagRaw: rule.tagRaw,
            stateRaw: RuleVersionState.active.rawValue,
            ciphertext: ct,
            nonce: nonce,
            proposedAt: Date(),
            proposedByUserRecordName: myUserRecordName,
            proposedByDisplayName: myDisplayName
        )
        modelContext.insert(newVersion)
        if rule.versions == nil { rule.versions = [] }
        rule.versions?.append(newVersion)

        let ruleID = rule.id
        let newID = newVersion.id
        let priorActive = try modelContext.fetch(
            FetchDescriptor<RuleVersion>(
                predicate: #Predicate { $0.ruleID == ruleID && $0.stateRaw == "active" && $0.id != newID }
            )
        ).first
        priorActive?.stateRaw = RuleVersionState.superseded.rawValue
        priorActive?.supersededByVersionID = newVersion.id

        try modelContext.save()

        var envsToSave = [versionEnvelope(for: newVersion)]
        if let prior = priorActive { envsToSave.append(versionEnvelope(for: prior)) }
        try await gateway.saveVersionsAtomically(envsToSave)
        try await gateway.saveRule(RuleEnvelope(
            id: rule.id, tagRaw: rule.tagRaw,
            createdAt: rule.createdAt,
            createdByUserRecordName: rule.createdByUserRecordName,
            deletedAt: nil
        ))
        return newVersion
    }

    func deleteRule(_ rule: Rule) async throws {
        rule.deletedAt = Date()
        try modelContext.save()
        try await gateway.saveRule(RuleEnvelope(
            id: rule.id, tagRaw: rule.tagRaw,
            createdAt: rule.createdAt,
            createdByUserRecordName: rule.createdByUserRecordName,
            deletedAt: rule.deletedAt
        ))
    }

    // MARK: — Undelete

    func undelete(_ rule: Rule) async throws {
        rule.deletedAt = nil
        try modelContext.save()
        try await gateway.saveRule(RuleEnvelope(
            id: rule.id, tagRaw: rule.tagRaw,
            createdAt: rule.createdAt,
            createdByUserRecordName: rule.createdByUserRecordName,
            deletedAt: nil
        ))
    }

    // MARK: — Envelope helper

    func versionEnvelope(for v: RuleVersion, etag: String? = nil) -> RuleVersionEnvelope {
        RuleVersionEnvelope(
            id: v.id, ruleID: v.ruleID, ruleTagRaw: v.ruleTagRaw,
            stateRaw: v.stateRaw,
            ciphertext: v.ciphertext, nonce: v.nonce,
            rejectionReasonCiphertext: nil, rejectionReasonNonce: nil,
            proposedAt: v.proposedAt,
            proposedByUserRecordName: v.proposedByUserRecordName,
            proposedByDisplayName: v.proposedByDisplayName,
            decidedAt: nil, decidedByUserRecordName: nil, decidedByDisplayName: nil,
            counteredByVersionID: nil,
            supersededByVersionID: v.supersededByVersionID,
            isDeletionRequest: false,
            etag: etag
        )
    }

    // MARK: — Encrypted content (body + optional description)

    /// The rule body and its optional description are packed together inside the
    /// SAME encrypted blob (ciphertext/nonce), so the description stays E2E-encrypted
    /// and needs no new CloudKit field / schema change. Rules created before this
    /// change have a plain-string plaintext and decode via the legacy fallback.
    private struct RuleContent: Codable {
        let body: String
        let description: String?
    }

    private func sealRuleContent(body: String, description: String?) throws -> (Data, Data) {
        let trimmed = description?.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = RuleContent(body: body, description: (trimmed?.isEmpty == false) ? trimmed : nil)
        let data = (try? JSONEncoder().encode(content)) ?? Data(body.utf8)
        return try cryptoSession.seal(data)
    }

    private func decodedContent(for version: RuleVersion) -> RuleContent? {
        guard let plain = try? cryptoSession.open(ciphertext: version.ciphertext, nonce: version.nonce) else { return nil }
        if let content = try? JSONDecoder().decode(RuleContent.self, from: plain) {
            return content
        }
        // Legacy rule: plaintext is the raw body string.
        return RuleContent(body: String(decoding: plain, as: UTF8.self), description: nil)
    }

    // MARK: — Decrypt helpers

    func decryptedBody(for version: RuleVersion) -> String? {
        decodedContent(for: version)?.body
    }

    func decryptedDescription(for version: RuleVersion) -> String? {
        decodedContent(for: version)?.description
    }

    // MARK: — State accessors

    var activeRules: [Rule] {
        (try? modelContext.fetch(
            FetchDescriptor<Rule>(predicate: #Predicate { $0.deletedAt == nil })
        )) ?? []
    }

    var recentlyDeletedRules: [Rule] {
        let cutoff = Date(timeIntervalSinceNow: -30 * 86400)
        return (try? modelContext.fetch(
            FetchDescriptor<Rule>(
                predicate: #Predicate { $0.deletedAt != nil && $0.deletedAt! > cutoff }
            )
        )) ?? []
    }

    // MARK: — Zone sync

    /// Incremental-fetch token (rule deletions are soft — synced via `deletedAt` upserts —
    /// but the token avoids refetching the whole zone on every change).
    private static let changeTokenKey = "duet.rules.changeToken"

    func handleIncomingZoneChange() async {
        do {
            let token = UserDefaults.standard.data(forKey: Self.changeTokenKey)
            let changes = try await gateway.fetchChanges(since: token)
            for env in changes.rules { try upsertRule(env) }
            for env in changes.versions { try upsertVersion(env) }
            try cleanupGhostRules()
            try modelContext.save()
            if let newToken = changes.newToken {
                UserDefaults.standard.set(newToken, forKey: Self.changeTokenKey)
            }
            partnerKeyAvailable = partnership.partnerPublicKey != nil
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            UserDefaults.standard.removeObject(forKey: Self.changeTokenKey)
            await handleIncomingZoneChange()
        } catch {
            logger.error("handleIncomingZoneChange failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// Soft-deletes Rule objects with no versions after a 1-hour grace period.
    /// These are ghost records synced from iCloud on fresh install.
    private func cleanupGhostRules() throws {
        let graceCutoff = Date().addingTimeInterval(-3600)
        let ghosts = try modelContext.fetch(
            FetchDescriptor<Rule>(predicate: #Predicate { $0.deletedAt == nil })
        ).filter { $0.createdAt < graceCutoff && ($0.versions ?? []).isEmpty }
        let now = Date()
        ghosts.forEach { $0.deletedAt = now }
        if !ghosts.isEmpty {
            logger.info("cleanupGhostRules: soft-deleted \(ghosts.count) rule(s) with no versions")
        }
    }

// MARK: — Solo backfill

    /// One-time solo→paired backfill: stamps creator IDs, re-encrypts solo-key version
    /// bodies with the couple's shared key, then pushes rules + versions. Idempotent.
    func soloBackfill(soloSession: MessageCryptoSession?) async -> Bool {
        let rules = (try? modelContext.fetch(FetchDescriptor<Rule>())) ?? []
        let versions = (try? modelContext.fetch(FetchDescriptor<RuleVersion>())) ?? []
        for version in versions {
            guard !version.ciphertext.isEmpty else { continue }
            if (try? cryptoSession.open(ciphertext: version.ciphertext, nonce: version.nonce)) == nil,
               let solo = soloSession,
               let plain = try? solo.open(ciphertext: version.ciphertext, nonce: version.nonce),
               let sealed = try? cryptoSession.seal(plain) {
                version.ciphertext = sealed.ciphertext
                version.nonce = sealed.nonce
            }
        }
        for rule in rules where rule.createdByUserRecordName.isEmpty {
            rule.createdByUserRecordName = myUserRecordName
        }
        try? modelContext.save()
        var ok = true
        for rule in rules {
            do {
                try await gateway.saveRule(RuleEnvelope(
                    id: rule.id, tagRaw: rule.tagRaw, createdAt: rule.createdAt,
                    createdByUserRecordName: rule.createdByUserRecordName, deletedAt: rule.deletedAt
                ))
            } catch { ok = false }
        }
        for version in versions {
            do { try await gateway.saveVersion(versionEnvelope(for: version)) } catch { ok = false }
        }
        return ok
    }

    private func upsertRule(_ env: RuleEnvelope) throws {
        let id = env.id
        if let existing = try modelContext.fetch(
            FetchDescriptor<Rule>(predicate: #Predicate { $0.id == id })
        ).first {
            existing.tagRaw = env.tagRaw
            existing.deletedAt = env.deletedAt
        } else {
            modelContext.insert(Rule(
                id: env.id, tag: RuleTag(rawValue: env.tagRaw) ?? .misc,
                createdAt: env.createdAt,
                createdByUserRecordName: env.createdByUserRecordName,
                deletedAt: env.deletedAt
            ))
        }
    }

    private func upsertVersion(_ env: RuleVersionEnvelope) throws {
        let mappedState: String
        switch env.stateRaw {
        case RuleVersionState.active.rawValue: mappedState = RuleVersionState.active.rawValue
        case RuleVersionState.superseded.rawValue: mappedState = RuleVersionState.superseded.rawValue
        default: mappedState = RuleVersionState.superseded.rawValue
        }

        let id = env.id
        if let existing = try modelContext.fetch(
            FetchDescriptor<RuleVersion>(predicate: #Predicate { $0.id == id })
        ).first {
            existing.stateRaw = mappedState
            existing.supersededByVersionID = env.supersededByVersionID
        } else {
            let v = RuleVersion(
                id: env.id, ruleID: env.ruleID, ruleTagRaw: env.ruleTagRaw,
                stateRaw: mappedState,
                ciphertext: env.ciphertext, nonce: env.nonce,
                proposedAt: env.proposedAt,
                proposedByUserRecordName: env.proposedByUserRecordName,
                proposedByDisplayName: env.proposedByDisplayName
            )
            v.supersededByVersionID = env.supersededByVersionID
            modelContext.insert(v)
            let ruleID = env.ruleID
            if let rule = try? modelContext.fetch(
                FetchDescriptor<Rule>(predicate: #Predicate { $0.id == ruleID })
            ).first {
                if rule.versions == nil { rule.versions = [] }
                rule.versions?.append(v)
            }
        }
    }

    // MARK: — Subscription

    func ensureSubscription() async {
        try? await gateway.ensureVersionSubscription()
    }
}
