@testable import Duet
import Foundation
import Testing

struct RuleVersionStateTests {
    @Test func twoStatesExist() {
        #expect(RuleVersionState.allCases.count == 2)
    }

    @Test func rawValuesAreStable() {
        #expect(RuleVersionState.active.rawValue == "active")
        #expect(RuleVersionState.superseded.rawValue == "superseded")
    }
}
