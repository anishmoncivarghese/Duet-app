// Duet/Duet/Features/Messaging/Services/MessageNotificationPresenter.swift
//
// Shows a lock-screen / banner notification with the FULL decrypted text of an
// incoming partner message ("Teenu: see you at 6").
//
// Why local notifications (not a Notification Service Extension):
// CloudKit query subscriptions — the only subscription type whose push payload
// carries record fields for an NSE to decrypt — are NOT supported on the SHARED
// database. The acceptor's messaging gateway uses the shared DB, so a query
// subscription there is rejected by CloudKit. Instead we ride the EXISTING silent
// zone subscription (`ensureMessageSubscription`), which wakes BOTH partners'
// apps into `handleIncomingZoneChange`. The woken app already holds the symmetric
// key, so it decrypts locally and posts this notification. This works symmetrically
// for inviter and acceptor and needs no extension target.
//
// Limitation: silent pushes are not delivered while the app is force-quit by the
// user — same constraint the location-request feature already lives with.
import Foundation
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

/// A fully-rendered notification ready to hand to the system.
struct PendingMessageNotification: Equatable, Sendable {
    let title: String       // sender display name
    let body: String        // decrypted text, or a placeholder for voice/photo
    let threadID: UUID       // so a tap can open the right thread
}

/// Pure mapping from an incoming message envelope to a notification (or `nil` when
/// no notification should be shown). Lives apart from any system API so it is unit
/// testable with a fake `decrypt`.
enum MessageNotificationBuilder {
    /// - Parameter decrypt: opens `(ciphertext, nonce)` to plaintext; throws on failure.
    static func build(
        from env: MessageEnvelope,
        myUserRecordName: String,
        decrypt: (Data, Data) throws -> Data
    ) -> PendingMessageNotification? {
        // Never notify for my own messages echoing back through sync.
        guard env.senderUserRecordName != myUserRecordName else { return nil }

        let body: String
        switch MessageContentKind(rawValue: env.contentKindRaw) {
        case .text:
            guard let data = try? decrypt(env.ciphertext, env.nonce),
                  let text = String(data: data, encoding: .utf8),
                  !text.isEmpty else { return nil }   // undecryptable → stay silent rather than show garbage
            body = text
        case .voice:
            body = "🎙 Voice note"
        case .photo:
            body = "📷 Photo"
        case .none:
            return nil
        }

        let title = env.senderDisplayName.isEmpty ? "New message" : env.senderDisplayName
        return PendingMessageNotification(title: title, body: body, threadID: env.threadID)
    }
}

/// Abstraction over the system notification center so the coordinator can be tested
/// with a spy.
protocol MessageNotifying: Sendable {
    @MainActor func post(_ notification: PendingMessageNotification)
}

/// Live implementation: posts through `UNUserNotificationCenter`. Suppresses the
/// notification when the app is already active in the foreground — the user is
/// looking at the app and live sync surfaces the message without a banner.
final class SystemMessageNotifier: MessageNotifying {
    @MainActor
    func post(_ notification: PendingMessageNotification) {
        #if canImport(UIKit)
        if UIApplication.shared.applicationState == .active { return }
        #endif
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        content.threadIdentifier = notification.threadID.uuidString
        // Plain top-level key — AppDelegate's tap handler reads this to open the thread.
        content.userInfo = ["threadID": notification.threadID.uuidString]
        let request = UNNotificationRequest(
            identifier: "duet.message.\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
