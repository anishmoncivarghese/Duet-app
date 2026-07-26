// Duet/NotificationService/NotificationService.swift
// REQUIRES Phase E1: Add this file to the NotificationService Xcode target.
// Also add CKQueryFields.swift and MessageContent.swift (VoicePreviewMeta) to the NSE target.
import CloudKit
import CryptoKit
import Foundation
import UserNotifications

final class NotificationService: UNNotificationServiceExtension {
    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var bestAttempt: UNMutableNotificationContent?

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        self.contentHandler = contentHandler
        bestAttempt = request.content.mutableCopy() as? UNMutableNotificationContent
        guard let content = bestAttempt else { return contentHandler(request.content) }

        // Parse the push with CloudKit's own parser — the raw key layout under "ck" is
        // undocumented and the hand parser's assumed shape (ck.qry.rec.fields) does not
        // match what production actually sends (build 254 banners fell back to the generic
        // body). recordFields is the official home of the subscription's desiredKeys.
        let userInfo = request.content.userInfo
        var sender: String?
        var payloadB64: String?
        if let qn = CKNotification(fromRemoteNotificationDictionary: userInfo) as? CKQueryNotification,
           let rf = qn.recordFields {
            sender = rf["senderDisplayName"] as? String
            payloadB64 = rf["threadDisplayName"] as? String
        }
        // Fallback to the raw parser in case the official one returns nothing.
        let fields = CKQueryFields(userInfo: userInfo)
        if sender == nil { sender = fields.string("senderDisplayName") }
        if payloadB64 == nil { payloadB64 = fields.string("threadDisplayName") }

        if let sender { content.title = sender }

        // CloudKit can't carry Bytes fields in a notification ("unsupported field type"),
        // and only allows 3 desiredKeys — so the encrypted payload (12-byte nonce followed by
        // the ciphertext+16-byte tag) rides base64-encoded inside the already-deployed
        // `threadDisplayName` STRING field. Decode it here and decrypt. Text is the only kind
        // sent (voice/photo deferred), so we always render the plaintext as the body.
        guard let b64 = payloadB64,
              let payload = Data(base64Encoded: b64),
              payload.count > 12 + 16,
              let key = NSEKeychain.sharedKey() else {
            content.body = "New message"
            return contentHandler(content)
        }
        let nonce = Data(payload.prefix(12))
        let ctWithTag = Data(payload.dropFirst(12))

        do {
            let nonceObj = try ChaChaPoly.Nonce(data: nonce)
            let tag = ctWithTag.suffix(16)
            let body = ctWithTag.prefix(ctWithTag.count - 16)
            let sealed = try ChaChaPoly.SealedBox(nonce: nonceObj, ciphertext: body, tag: tag)
            let plain = try ChaChaPoly.open(sealed, using: SymmetricKey(data: key))
            content.body = String(decoding: plain, as: UTF8.self)
            contentHandler(content)
        } catch {
            content.body = "New message"
            contentHandler(content)
        }
    }

    override func serviceExtensionTimeWillExpire() {
        if let content = bestAttempt, let handler = contentHandler {
            content.body = "New message"
            handler(content)
        }
    }

    private func fallback(for kind: String?) -> String {
        switch kind {
        case "voice": return "Voice note"
        case "photo": return "Photo"
        default:      return "New message"
        }
    }

    private func formatDuration(_ seconds: Double) -> String {
        let m = Int(seconds) / 60
        let s = Int(seconds) % 60
        return String(format: "%d:%02d", m, s)
    }
}

/// Minimal Keychain reader for the NSE — reads the partnership-scoped shared symmetric key
/// that `MessageCryptoSession` persists. Lives in the extension target only;
/// the main app uses `KeychainStore` instead.
enum NSEKeychain {
    static let label = "com.anishvarghese.Duet.messaging.sharedKey"
    static func sharedKey() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccessGroup as String: "65UF42MSBU.com.anishvarghese.Duet",
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecAttrLabel as String: label,
            kSecReturnData as String: true
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return data
    }
}
