import Foundation
import SwiftData

@Model
final class Reaction {
    var id: UUID = UUID()
    var messageID: UUID = UUID()
    var senderUserRecordName: String = ""
    var emoji: String = ""
    var sentAt: Date = Date()
    var message: Message?

    init(
        id: UUID = UUID(),
        messageID: UUID = UUID(),
        senderUserRecordName: String = "",
        emoji: String = "",
        sentAt: Date = Date()
    ) {
        self.id = id
        self.messageID = messageID
        self.senderUserRecordName = senderUserRecordName
        self.emoji = emoji
        self.sentAt = sentAt
    }
}
