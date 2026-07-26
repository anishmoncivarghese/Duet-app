// Duet/Duet/Features/Messaging/Services/MessagePingGateway.swift
//
// Reliable, full-text message notifications — even when the receiver's app is
// fully closed (which silent CloudKit zone pushes can't do).
//
// On send, we write a tiny ENCRYPTED preview ("ping") to a PUBLIC-database slot
// addressed to the partner. The partner has a `CKQuerySubscription` on their slot
// configured as an ALERT push with `desiredKeys`, so CloudKit delivers a real,
// high-priority notification carrying the encrypted bytes. The NotificationService
// extension decrypts them with the shared key → "Anish: see you at 6".
//
// Query subscriptions aren't allowed on the shared database (where messages live),
// but ARE allowed on the public database — same proven pattern as the Find/location
// "request location" feature. The ping is E2E-encrypted, so the public DB only ever
// holds ciphertext.
import CloudKit
import Foundation

struct MessagePingEnv: Sendable {
    let senderDisplayName: String
    let threadDisplayName: String
    let threadID: String
    let contentKindRaw: String
    let ciphertext: Data?   // nil → NSE shows a generic body (e.g. payload too large)
    let nonce: Data?
    let sentAt: Date
}

protocol MessagePingGateway: Sendable {
    /// Overwrites the partner's ping slot with the latest message preview, triggering
    /// their alert push. Best-effort — a failure must never block the real message send.
    func writePing(_ env: MessagePingEnv, toSlot slotKey: String) async throws
    /// Subscribes THIS device's own ping slot so the partner's sends notify us.
    func ensurePingSubscription(slotKey: String) async throws
}

final class LiveMessagePingGateway: MessagePingGateway {
    private let db: CKDatabase

    init(container: CKContainer) {
        // Public database: query subscriptions (needed to carry record fields into the
        // push for the NSE) are supported here, unlike the shared database.
        self.db = container.publicCloudDatabase
    }

    func writePing(_ env: MessagePingEnv, toSlot slotKey: String) async throws {
        let id = CKRecord.ID(recordName: slotKey)
        let record: CKRecord
        if let existing = try? await db.record(for: id) {
            record = existing                       // reuse change tag → update the slot
        } else {
            record = CKRecord(recordType: "CD_MessagePing", recordID: id)
        }
        record["senderDisplayName"] = env.senderDisplayName as CKRecordValue
        record["sentAt"] = env.sentAt as CKRecordValue
        if let ct = env.ciphertext, let n = env.nonce {
            // CloudKit can't carry Bytes fields in a notification ("unsupported field type"),
            // and adding a new field would need a Production deploy — so pack the base64 payload
            // (12-byte nonce + ciphertext+tag) into the already-deployed `threadDisplayName`
            // STRING field. The NSE decodes + decrypts it.
            var payload = n
            payload.append(ct)
            record["threadDisplayName"] = payload.base64EncodedString() as CKRecordValue
        } else {
            record["threadDisplayName"] = nil   // no payload → NSE shows a generic body
        }
        _ = try await db.save(record)
    }

    func ensurePingSubscription(slotKey: String) async throws {
        let subID = CKSubscription.ID("msgping.\(slotKey)")
        // Delete any existing version first, then re-create — so config changes (e.g. the
        // content-available flag) always take effect, and we never end up with two subs on
        // the same slot firing duplicate pushes.
        _ = try? await db.deleteSubscription(withID: subID)
        let predicate = NSPredicate(format: "recordID == %@", CKRecord.ID(recordName: slotKey))
        let sub = CKQuerySubscription(
            recordType: "CD_MessagePing",
            predicate: predicate,
            subscriptionID: subID,
            options: [.firesOnRecordCreation, .firesOnRecordUpdate]
        )
        let info = CKSubscription.NotificationInfo()
        info.alertBody = "New message"          // fallback; the NSE replaces it with the text
        info.soundName = "default"
        info.shouldSendMutableContent = true    // wake the NSE to decrypt + rewrite the body
        info.shouldSendContentAvailable = true  // ALSO wake the app in background to sync the real message
        info.category = "message"
        // Only 2 String desiredKeys: CloudKit caps the count at 3 AND rejects Bytes fields
        // ("unsupported field type"). senderDisplayName = title; threadDisplayName carries the
        // base64(nonce+ciphertext) payload that the NSE decodes + decrypts. Both are already
        // in the deployed schema → no new Production deploy.
        info.desiredKeys = ["senderDisplayName", "threadDisplayName"]
        sub.notificationInfo = info
        _ = try await db.save(sub)
    }
}
