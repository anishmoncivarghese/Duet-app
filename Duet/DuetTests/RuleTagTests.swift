@testable import Duet
import Foundation
import Testing

struct RuleTagTests {
    @Test func allTagsHaveStableRawValues() {
        let expected: [RuleTag: String] = [
            .chores: "chores", .money: "money", .conflict: "conflict",
            .communication: "communication", .family: "family",
            .intimacy: "intimacy", .misc: "misc"
        ]
        for (tag, raw) in expected {
            #expect(tag.rawValue == raw)
        }
    }

    @Test func displayNamesArePresentForAllTags() {
        for tag in RuleTag.allCases {
            #expect(tag.displayName.isEmpty == false)
        }
    }

    @Test func sevenTagsExist() {
        #expect(RuleTag.allCases.count == 7)
    }
}
