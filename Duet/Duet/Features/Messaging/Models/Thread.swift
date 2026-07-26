import Foundation
import SwiftData

@Model
final class Thread {
    var id: UUID = UUID()
    var parentKindRaw: String = ThreadParentKind.standalone.rawValue
    var parentID: UUID?
    var createdAt: Date = Date()
    var lastActivity: Date = Date()
    var messageCount: Int = 0

    @Relationship(deleteRule: .cascade, inverse: \Message.thread) var messages: [Message]? = []
    var memory: Memory?
    var rule: Rule?

    init(
        id: UUID = UUID(),
        parentKindRaw: String = ThreadParentKind.standalone.rawValue,
        parentID: UUID? = nil,
        createdAt: Date = Date(),
        lastActivity: Date = Date()
    ) {
        self.id = id
        self.parentKindRaw = parentKindRaw
        self.parentID = parentID
        self.createdAt = createdAt
        self.lastActivity = lastActivity
        self.messageCount = 0
    }
}
