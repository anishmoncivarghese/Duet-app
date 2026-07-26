// Duet/Duet/Features/Messaging/Services/CKQueryFields.swift
// Shared between the main app target and the NotificationService extension.
// Extension adds this file to its own target membership via Xcode (see Phase E1).
import Foundation

struct CKQueryFields {
    private let raw: [String: Any]

    init(userInfo: [AnyHashable: Any]) {
        let ck = userInfo["ck"] as? [String: Any] ?? [:]
        let qry = ck["qry"] as? [String: Any] ?? [:]
        let rec = qry["rec"] as? [String: Any] ?? [:]
        self.raw = (rec["fields"] as? [String: Any]) ?? [:]
    }

    func string(_ key: String) -> String? {
        guard let entry = raw[key] as? [String: Any] else { return nil }
        return entry["value"] as? String
    }

    func bytes(_ key: String) -> Data? {
        guard let entry = raw[key] as? [String: Any],
              let b64 = entry["value"] as? String,
              let data = Data(base64Encoded: b64) else { return nil }
        return data
    }
}
