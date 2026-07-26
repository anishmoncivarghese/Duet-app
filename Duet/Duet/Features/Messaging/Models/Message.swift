import Foundation
import SwiftData

@Model
final class Message {
    var id: UUID = UUID()
    var threadID: UUID = UUID()
    var senderUserRecordName: String = ""
    var senderDisplayName: String = ""
    var threadDisplayName: String = ""
    var sentAt: Date = Date()
    var contentKindRaw: String = ""
    var ciphertext: Data = Data()
    var nonce: Data = Data()
    var assetRef: String?
    var assetSize: Int?

    @Relationship(deleteRule: .cascade, inverse: \Reaction.message) var reactions: [Reaction]? = []
    var thread: Thread?

    init(
        id: UUID = UUID(),
        threadID: UUID = UUID(),
        senderUserRecordName: String = "",
        senderDisplayName: String = "",
        threadDisplayName: String = "",
        sentAt: Date = Date(),
        contentKindRaw: String = "",
        ciphertext: Data = Data(),
        nonce: Data = Data(),
        assetRef: String? = nil,
        assetSize: Int? = nil
    ) {
        self.id = id
        self.threadID = threadID
        self.senderUserRecordName = senderUserRecordName
        self.senderDisplayName = senderDisplayName
        self.threadDisplayName = threadDisplayName
        self.sentAt = sentAt
        self.contentKindRaw = contentKindRaw
        self.ciphertext = ciphertext
        self.nonce = nonce
        self.assetRef = assetRef
        self.assetSize = assetSize
    }
}

enum MessageContentKind: String, Codable, Sendable, CaseIterable {
    case text, voice, photo
}
