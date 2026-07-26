import Foundation

enum ThreadReadState {
    static func lastRead(_ id: UUID) -> Date {
        UserDefaults.standard.object(forKey: "lastRead.\(id)") as? Date ?? .distantPast
    }

    static func markRead(_ id: UUID) {
        UserDefaults.standard.set(Date(), forKey: "lastRead.\(id)")
    }

    static func unreadCount(in messages: [Message], myUserRecordName: String, threadID: UUID) -> Int {
        let cutoff = lastRead(threadID)
        return messages.filter {
            $0.sentAt > cutoff && $0.senderUserRecordName != myUserRecordName
        }.count
    }
}
