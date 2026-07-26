import Foundation
import SwiftData

@Model
final class RuleVersion {
    var id: UUID = UUID()
    var ruleID: UUID = UUID()
    var ruleTagRaw: String = RuleTag.misc.rawValue

    var stateRaw: String = RuleVersionState.active.rawValue
    var ciphertext: Data = Data()
    var nonce: Data = Data()

    var proposedAt: Date = Date()
    var proposedByUserRecordName: String = ""
    var proposedByDisplayName: String = ""

    var supersededByVersionID: UUID?
    var rule: Rule?

    init(
        id: UUID = UUID(),
        ruleID: UUID = UUID(),
        ruleTagRaw: String = RuleTag.misc.rawValue,
        stateRaw: String = RuleVersionState.active.rawValue,
        ciphertext: Data = Data(),
        nonce: Data = Data(),
        proposedAt: Date = Date(),
        proposedByUserRecordName: String = "",
        proposedByDisplayName: String = ""
    ) {
        self.id = id
        self.ruleID = ruleID
        self.ruleTagRaw = ruleTagRaw
        self.stateRaw = stateRaw
        self.ciphertext = ciphertext
        self.nonce = nonce
        self.proposedAt = proposedAt
        self.proposedByUserRecordName = proposedByUserRecordName
        self.proposedByDisplayName = proposedByDisplayName
    }
}
