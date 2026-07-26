import Foundation
import SwiftData

@Model
final class Rule {
    var id: UUID = UUID()
    var tagRaw: String = RuleTag.misc.rawValue
    var createdAt: Date = Date()
    var createdByUserRecordName: String = ""
    var deletedAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \RuleVersion.rule) var versions: [RuleVersion]? = []
    @Relationship(inverse: \Thread.rule) var thread: Thread?

    init(
        id: UUID = UUID(),
        tag: RuleTag = .misc,
        createdAt: Date = Date(),
        createdByUserRecordName: String = "",
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.tagRaw = tag.rawValue
        self.createdAt = createdAt
        self.createdByUserRecordName = createdByUserRecordName
        self.deletedAt = deletedAt
    }
}
