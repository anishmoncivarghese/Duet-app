// Duet/Duet/Features/Messaging/Services/LiveMessagingGateway.swift
import CloudKit
import Foundation

final class LiveMessagingGateway: MessagingGateway, @unchecked Sendable {
    private let container: CKContainer
    private let database: CKDatabase
    private let zoneID: CKRecordZone.ID

    init(container: CKContainer, zoneID: CKRecordZone.ID, iAmInviter: Bool) {
        self.container = container
        self.database = iAmInviter ? container.privateCloudDatabase : container.sharedCloudDatabase
        self.zoneID = zoneID
    }

    /// The PairingShare root record that owns the CKShare for this zone.
    /// Setting record.parent to this reference adds new records to the share's
    /// hierarchy, which is required for participants (acceptor) to CREATE records
    /// in a record-level CKShare (participants can only create in-hierarchy records).
    private var shareRootRef: CKRecord.Reference {
        let rootID = CKRecord.ID(
            recordName: PairingConstants.pairingShareRootRecordName,
            zoneID: zoneID
        )
        return CKRecord.Reference(recordID: rootID, action: .none)
    }

    private func addToShareHierarchy(_ record: CKRecord) {
        record.parent = shareRootRef
    }

    func saveMessage(_ env: MessageEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: "CD_Message", recordID: id)
        record["id"] = env.id.uuidString as NSString
        record["threadID"] = env.threadID.uuidString as NSString
        record["senderUserRecordName"] = env.senderUserRecordName as NSString
        record["senderDisplayName"] = env.senderDisplayName as NSString
        record["threadDisplayName"] = env.threadDisplayName as NSString
        record["sentAt"] = env.sentAt as NSDate
        record["contentKindRaw"] = env.contentKindRaw as NSString
        record["ciphertext"] = env.ciphertext as NSData
        record["nonce"] = env.nonce as NSData
        if let ref = env.assetRef { record["assetRef"] = ref as NSString }
        if let size = env.assetSize { record["assetSize"] = NSNumber(value: size) }
        addToShareHierarchy(record)
        do {
            try await save(record)
        } catch MessagingGatewayError.wrapped(let code, _) where code == .serverRecordChanged {
            // Record already exists — message saved on a prior attempt that returned a
            // network error. Messages are immutable; treat as success.
        }
    }

    func saveThread(_ env: ThreadEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: "CD_Thread", recordID: id)
        record["id"] = env.id.uuidString as NSString
        record["parentKindRaw"] = env.parentKindRaw as NSString
        if let parentID = env.parentID { record["parentID"] = parentID.uuidString as NSString }
        record["createdAt"] = env.createdAt as NSDate
        record["lastActivity"] = env.lastActivity as NSDate
        addToShareHierarchy(record)
        try await save(record)
    }

    func saveMemory(_ env: MemoryEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: "CD_Memory", recordID: id)
        record["id"] = env.id.uuidString as NSString
        record["title"] = env.title as NSString
        record["emoji"] = env.emoji as NSString
        record["createdAt"] = env.createdAt as NSDate
        record["createdByUserRecordName"] = env.createdByUserRecordName as NSString
        record["threadID"] = env.threadID.uuidString as NSString
        addToShareHierarchy(record)
        try await save(record)
    }

    func saveReaction(_ env: ReactionEnvelope) async throws {
        let id = CKRecord.ID(recordName: env.id.uuidString, zoneID: zoneID)
        let record = CKRecord(recordType: "CD_Reaction", recordID: id)
        record["id"] = env.id.uuidString as NSString
        record["messageID"] = env.messageID.uuidString as NSString
        record["senderUserRecordName"] = env.senderUserRecordName as NSString
        record["emoji"] = env.emoji as NSString
        record["sentAt"] = env.sentAt as NSDate
        addToShareHierarchy(record)
        try await save(record)
    }

    func saveEncryptedAsset(localFileURL: URL) async throws -> String {
        let id = UUID().uuidString
        let recordID = CKRecord.ID(recordName: id, zoneID: zoneID)
        let record = CKRecord(recordType: "CD_EncryptedAsset", recordID: recordID)
        record["payload"] = CKAsset(fileURL: localFileURL)
        addToShareHierarchy(record)
        try await save(record)
        return id
    }

    func fetchEncryptedAsset(recordID: String) async throws -> URL {
        let id = CKRecord.ID(recordName: recordID, zoneID: zoneID)
        let record = try await database.record(for: id)
        guard let asset = record["payload"] as? CKAsset, let fileURL = asset.fileURL else {
            throw MessagingGatewayError.assetNotFound
        }
        let dest = FileManager.default.temporaryDirectory
            .appending(path: "asset-\(recordID).bin")
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.copyItem(at: fileURL, to: dest)
        return dest
    }

    func fetchChanges(since: Data?) async throws -> ZoneChanges {
        let token = since.flatMap {
            try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0)
        }
        return try await withCheckedThrowingContinuation { cont in
            var messages: [MessageEnvelope] = []
            var threads: [ThreadEnvelope] = []
            var memories: [MemoryEnvelope] = []
            var reactions: [ReactionEnvelope] = []
            var deletedRecordNames: [String] = []

            let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration(
                previousServerChangeToken: token, resultsLimit: nil, desiredKeys: nil
            )
            let op = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [zoneID],
                configurationsByRecordZoneID: [zoneID: config]
            )

            op.recordWasChangedBlock = { _, result in
                guard case .success(let record) = result else { return }
                switch record.recordType {
                case "CD_Message":  if let m = Self.message(from: record) { messages.append(m) }
                case "CD_Thread":   if let t = Self.thread(from: record) { threads.append(t) }
                case "CD_Memory":   if let mem = Self.memory(from: record) { memories.append(mem) }
                case "CD_Reaction": if let r = Self.reaction(from: record) { reactions.append(r) }
                default: break
                }
            }
            op.recordWithIDWasDeletedBlock = { recordID, _ in
                deletedRecordNames.append(recordID.recordName)
            }
            op.recordZoneFetchResultBlock = { _, result in
                switch result {
                case .success(let outcome):
                    let newToken = (try? NSKeyedArchiver.archivedData(
                        withRootObject: outcome.serverChangeToken,
                        requiringSecureCoding: true
                    ))
                    cont.resume(returning: ZoneChanges(
                        messages: messages, threads: threads,
                        memories: memories, reactions: reactions,
                        deletedRecordNames: deletedRecordNames,
                        newToken: newToken
                    ))
                case .failure(let e):
                    cont.resume(throwing: e)
                }
            }
            op.fetchRecordZoneChangesResultBlock = { _ in }
            database.add(op)
        }
    }

    private static func message(from r: CKRecord) -> MessageEnvelope? {
        guard let id = (r["id"] as? String).flatMap(UUID.init),
              let threadID = (r["threadID"] as? String).flatMap(UUID.init),
              let sentAt = r["sentAt"] as? Date,
              let kind = r["contentKindRaw"] as? String,
              let ct = r["ciphertext"] as? Data,
              let nonce = r["nonce"] as? Data else { return nil }
        return MessageEnvelope(
            id: id, threadID: threadID,
            senderUserRecordName: (r["senderUserRecordName"] as? String) ?? "",
            senderDisplayName: (r["senderDisplayName"] as? String) ?? "",
            threadDisplayName: (r["threadDisplayName"] as? String) ?? "",
            sentAt: sentAt, contentKindRaw: kind,
            ciphertext: ct, nonce: nonce,
            assetRef: r["assetRef"] as? String,
            assetSize: (r["assetSize"] as? NSNumber)?.intValue
        )
    }

    private static func thread(from r: CKRecord) -> ThreadEnvelope? {
        guard let id = (r["id"] as? String).flatMap(UUID.init),
              let kind = r["parentKindRaw"] as? String,
              let createdAt = r["createdAt"] as? Date,
              let lastActivity = r["lastActivity"] as? Date else { return nil }
        return ThreadEnvelope(
            id: id, parentKindRaw: kind,
            parentID: (r["parentID"] as? String).flatMap(UUID.init),
            createdAt: createdAt, lastActivity: lastActivity
        )
    }

    private static func memory(from r: CKRecord) -> MemoryEnvelope? {
        guard let id = (r["id"] as? String).flatMap(UUID.init),
              let title = r["title"] as? String,
              let createdAt = r["createdAt"] as? Date,
              let threadID = (r["threadID"] as? String).flatMap(UUID.init) else { return nil }
        return MemoryEnvelope(
            id: id, title: title,
            emoji: (r["emoji"] as? String) ?? "💭",
            createdAt: createdAt,
            createdByUserRecordName: (r["createdByUserRecordName"] as? String) ?? "",
            threadID: threadID
        )
    }

    private static func reaction(from r: CKRecord) -> ReactionEnvelope? {
        guard let id = (r["id"] as? String).flatMap(UUID.init),
              let messageID = (r["messageID"] as? String).flatMap(UUID.init),
              let emoji = r["emoji"] as? String,
              let sentAt = r["sentAt"] as? Date else { return nil }
        return ReactionEnvelope(
            id: id, messageID: messageID,
            senderUserRecordName: (r["senderUserRecordName"] as? String) ?? "",
            emoji: emoji, sentAt: sentAt
        )
    }

    func ensureMessageSubscription() async throws {
        let subID = "messaging.zone.v2"
        let sub = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: subID)
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true   // silent push → triggers handleIncomingZoneChange
        info.shouldSendMutableContent = true     // NSE can process it
        sub.notificationInfo = info
        do {
            _ = try await database.save(sub)
        } catch let ck as CKError where ck.code == .serverRejectedRequest || ck.code == .permissionFailure {
            // Already exists or permissions issue — not fatal
        } catch let ck as CKError {
            throw MessagingGatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func deleteReaction(id: UUID) async throws {
        let recordID = CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
        do { try await database.deleteRecord(withID: recordID) }
        catch let ck as CKError where ck.code == .unknownItem { }
        catch let ck as CKError {
            throw MessagingGatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    func deleteThreadRecords(recordNames: [String]) async throws {
        let ids = recordNames.map { CKRecord.ID(recordName: $0, zoneID: zoneID) }
        guard !ids.isEmpty else { return }
        do {
            // Non-atomic so already-missing records (e.g. an asset never uploaded)
            // don't fail the whole delete.
            _ = try await database.modifyRecords(saving: [], deleting: ids, atomically: false)
        } catch let ck as CKError where ck.code == .unknownItem || ck.code == .partialFailure {
            // Records already gone — treat as success.
        } catch let ck as CKError {
            throw MessagingGatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }

    private func save(_ record: CKRecord) async throws {
        do { _ = try await database.save(record) }
        catch let ck as CKError {
            throw MessagingGatewayError.wrapped(code: ck.code, description: ck.localizedDescription)
        }
    }
}
