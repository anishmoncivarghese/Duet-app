// Duet/Duet/Features/Calendar/Services/CalendarPingGateway.swift
//
// Reliable calendar-add notifications — even when the partner's app is fully
// closed (which the silent CloudKit zone push on the shared database can't do,
// and which the shared database rejects a CKQuerySubscription for anyway).
//
// On add, we write a tiny PLAINTEXT "ping" (just the adder's display name) to a
// PUBLIC-database slot addressed to the partner. The partner has a
// `CKQuerySubscription` on their slot configured as an ALERT push with
// `desiredKeys`, so CloudKit delivers a real, high-priority notification.
// Calendar events are plaintext (unlike messages), so there is no encryption
// here — modeled directly on `MessagePingGateway.swift` minus the crypto.
//
// Query subscriptions aren't allowed on the shared database (where calendar
// events live), but ARE allowed on the public database — same proven pattern
// as messaging and the Find/location "request location" feature.
import CloudKit
import Foundation

struct CalendarPingEnv: Sendable {
    let adderDisplayName: String
    let sentAt: Date
}

protocol CalendarPingGateway: Sendable {
    /// Overwrites the partner's ping slot with the latest adder name, triggering
    /// their alert push. Best-effort — a failure must never block the real event add.
    func writePing(_ env: CalendarPingEnv, toSlot slotKey: String) async throws
    /// Subscribes THIS device's own ping slot so the partner's adds notify us.
    func ensurePingSubscription(slotKey: String) async throws
}

final class LiveCalendarPingGateway: CalendarPingGateway {
    static let recordType = "CD_CalendarPing"
    private let db: CKDatabase

    init(container: CKContainer) {
        // Public database: query subscriptions are supported here, unlike the
        // shared database where calendar events themselves live.
        self.db = container.publicCloudDatabase
    }

    func writePing(_ env: CalendarPingEnv, toSlot slotKey: String) async throws {
        let id = CKRecord.ID(recordName: slotKey)
        let record = (try? await db.record(for: id))
            ?? CKRecord(recordType: Self.recordType, recordID: id)
        record["adderDisplayName"] = env.adderDisplayName as CKRecordValue
        record["sentAt"] = env.sentAt as CKRecordValue
        _ = try await db.save(record)
    }

    func ensurePingSubscription(slotKey: String) async throws {
        let subID = CKSubscription.ID("calping.\(slotKey)")
        // Delete any existing version first, then re-create — so config changes
        // always take effect, and we never end up with two subs on the same slot
        // firing duplicate pushes.
        _ = try? await db.deleteSubscription(withID: subID)
        let predicate = NSPredicate(format: "recordID == %@", CKRecord.ID(recordName: slotKey))
        let sub = CKQuerySubscription(
            recordType: Self.recordType,
            predicate: predicate,
            subscriptionID: subID,
            options: [.firesOnRecordCreation, .firesOnRecordUpdate]
        )
        let info = CKSubscription.NotificationInfo()
        info.titleLocalizationKey = nil
        info.alertBody = "New shared event"          // NSE/app may refine with the name
        info.soundName = "default"
        info.shouldSendContentAvailable = true       // ALSO wake the app to fetch the event
        info.category = "calendar"
        info.desiredKeys = ["adderDisplayName"]
        sub.notificationInfo = info
        _ = try await db.save(sub)
    }
}

struct InMemoryCalendarPingGateway: CalendarPingGateway {
    final class Box: @unchecked Sendable {
        var subscribedSlots: [String] = []
        var writtenSlots: [String] = []
        var lastPing: CalendarPingEnv?
    }
    let box = Box()
    var subscribedSlots: [String] { box.subscribedSlots }
    var writtenSlots: [String] { box.writtenSlots }
    var lastPing: CalendarPingEnv? { box.lastPing }

    func writePing(_ env: CalendarPingEnv, toSlot slotKey: String) async throws {
        box.writtenSlots.append(slotKey)
        box.lastPing = env
    }

    func ensurePingSubscription(slotKey: String) async throws {
        box.subscribedSlots.append(slotKey)
    }
}
