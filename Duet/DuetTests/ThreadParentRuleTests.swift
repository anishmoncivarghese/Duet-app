// Duet/DuetTests/ThreadParentRuleTests.swift
@testable import Duet
import Foundation
import Testing

struct ThreadParentRuleTests {
    @Test func ruleRoundTrip() {
        let id = UUID()
        let parent = ThreadParent.rule(id)
        let (kind, outID) = parent.toRaw()
        #expect(kind == ThreadParentKind.rule.rawValue)
        #expect(outID == id)
        let restored = ThreadParent(kind: kind, id: outID)
        #expect(restored == .rule(id))
    }

    @Test func ruleKindRawValue() {
        #expect(ThreadParentKind.rule.rawValue == "rule")
    }

    @Test func ruleMissingIDFallsBackToStandalone() {
        let parent = ThreadParent(kind: ThreadParentKind.rule.rawValue, id: nil)
        #expect(parent == .standalone)
    }
}
