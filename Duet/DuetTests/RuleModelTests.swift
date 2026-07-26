@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct RuleModelTests {
    private func container() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: Rule.self, RuleVersion.self, Thread.self,
            configurations: config
        )
    }

    @Test func ruleDefaults() throws {
        let c = try container()
        let r = Rule()
        c.mainContext.insert(r)
        try c.mainContext.save()
        #expect(r.tagRaw == RuleTag.misc.rawValue)
        #expect(r.deletedAt == nil)
        #expect(r.versions?.isEmpty == true)
    }

    @Test func ruleVersionDefaults() throws {
        let c = try container()
        let v = RuleVersion()
        c.mainContext.insert(v)
        try c.mainContext.save()
        #expect(v.stateRaw == RuleVersionState.active.rawValue)
        #expect(v.ciphertext.isEmpty)
        #expect(v.nonce.isEmpty)
        #expect(v.supersededByVersionID == nil)
    }

    @Test func ruleHasVersionsRelationship() throws {
        let c = try container()
        let r = Rule(tag: .chores)
        let v = RuleVersion(ruleID: r.id, ruleTagRaw: r.tagRaw)
        r.versions = [v]
        c.mainContext.insert(r)
        c.mainContext.insert(v)
        try c.mainContext.save()
        #expect(r.versions?.count == 1)
        #expect(r.versions?.first?.id == v.id)
    }

    @Test func deletingRuleCascadesToVersions() throws {
        let c = try container()
        let r = Rule(tag: .money)
        let v = RuleVersion(ruleID: r.id, ruleTagRaw: r.tagRaw)
        r.versions = [v]
        c.mainContext.insert(r)
        c.mainContext.insert(v)
        try c.mainContext.save()
        c.mainContext.delete(r)
        try c.mainContext.save()
        let versions = try c.mainContext.fetch(FetchDescriptor<RuleVersion>())
        #expect(versions.isEmpty)
    }
}
