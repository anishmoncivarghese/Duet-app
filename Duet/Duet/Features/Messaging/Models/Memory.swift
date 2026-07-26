import Foundation
import SwiftData

@Model
final class Memory {
    var id: UUID = UUID()
    var title: String = ""
    var emoji: String = "💭"
    var createdAt: Date = Date()
    var createdByUserRecordName: String = ""

    @Relationship(deleteRule: .cascade, inverse: \Thread.memory) var thread: Thread?

    init(
        id: UUID = UUID(),
        title: String = "",
        emoji: String = "💭",
        createdAt: Date = Date(),
        createdByUserRecordName: String = ""
    ) {
        self.id = id
        self.title = title
        self.emoji = emoji
        self.createdAt = createdAt
        self.createdByUserRecordName = createdByUserRecordName
    }
}
