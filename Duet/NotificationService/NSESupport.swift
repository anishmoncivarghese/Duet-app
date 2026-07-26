// Duet/NotificationService/NSESupport.swift
// Self-contained types for the Notification Service Extension module.
// CKQueryFields and VoicePreviewMeta are duplicated here (not shared from the main
// target) because PBXFileSystemSynchronizedRootGroup cannot cross target boundaries.
//
// KEEP IN SYNC with:
//   - Duet/Duet/Features/Messaging/Services/CKQueryFields.swift  (CKQueryFields)
//   - Duet/Duet/Features/Messaging/Models/MessageContent.swift   (VoicePreviewMeta)
import Foundation

/// Parses CloudKit push notification userInfo to extract record field values.
/// Handles the CKQuerySubscription payload shape: ck.qry.rec.fields
struct CKQueryFields {
    private let raw: [String: Any]

    init(userInfo: [AnyHashable: Any]) {
        let ck = userInfo["ck"] as? [String: Any] ?? [:]
        let qry = ck["qry"] as? [String: Any] ?? [:]
        let rec = qry["rec"] as? [String: Any] ?? [:]
        // Production pushes carry desiredKeys under "af" ("additional fields" — the same
        // wording CloudKit's desiredKeys-limit error uses); the original assumption was
        // rec.fields. Accept either shape.
        self.raw = (rec["fields"] as? [String: Any]) ?? (qry["af"] as? [String: Any]) ?? [:]
    }

    func string(_ key: String) -> String? {
        // "af" values are plain strings; "rec.fields" values are {"value": ...} wrappers.
        if let plain = raw[key] as? String { return plain }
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

/// Voice message preview metadata — JSON-encoded inside the encrypted ciphertext.
/// Field names MUST match MessageContent.swift exactly for decode compatibility.
struct VoicePreviewMeta: Codable, Equatable, Sendable {
    var durationSeconds: Double
    var waveform: Data

    init(decoded data: Data) throws {
        self = try JSONDecoder().decode(Self.self, from: data)
    }
}
