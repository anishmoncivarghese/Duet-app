// Duet/DuetTests/RulesErrorTests.swift
@testable import Duet
import Foundation
import Testing

struct RulesErrorTests {
    @Test func rulesErrorIsEquatable() {
        #expect(RulesError.partnerKeyUnavailable == RulesError.partnerKeyUnavailable)
        #expect(RulesError.versionNotFound != RulesError.partnerKeyUnavailable)
    }

    @Test func allCasesDistinct() {
        let cases: [RulesError] = [.partnerKeyUnavailable, .versionNotFound]
        #expect(Set(cases.map { "\($0)" }).count == 2)
    }
}
