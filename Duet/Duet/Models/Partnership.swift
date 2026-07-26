import Foundation
import SwiftData

enum PairingStatus: String, Codable, Sendable {
    case solo
    case pending
    case active
    case unpaired
    case migrating
}

enum Weekday: String, Codable, Sendable {
    case sunday, monday, tuesday, wednesday, thursday, friday, saturday
}

@Model
final class Partnership {
    var id: UUID = UUID()
    var createdAt: Date = Date()

    var partnerAId: String?
    var partnerBId: String?
    var partnerADisplayName: String?
    var partnerBDisplayName: String?

    var pairingStatusRaw: String = PairingStatus.solo.rawValue
    var weekStartsOnRaw: String = Weekday.monday.rawValue

    // Added 2026-04-23 to support Messaging & Calls (#3):
    var myPublicKey: Data = Data()                 // 32 bytes; set during pair handshake
    var partnerPublicKey: Data?                    // populated when partner's record syncs in

    // Added 2026-05-04: inviter's iCloud record name, needed by the acceptor to
    // construct the correct sharedDB zone ID. Empty string = not yet set (inviter's phone).
    var partnerZoneOwnerName: String = ""

    // Added 2026-05-04: handshake key for the acceptor's public-DB response record.
    // Stored persistently so finalizeAsInviter can read it even in the recovery path
    // (app killed during pairing → phase resets to .idle, in-memory key is lost).
    // Format: "resp-<9-char manual code>". Cleared after the handshake is consumed.
    var pendingHandshakeKey: String = ""

    // Pairing bookkeeping:
    var unpairedAt: Date?                          // set when user unpairs; used for 30-day re-invite window
    var iAmPartnerA: Bool = true                   // inviter = A (true); acceptor = B (false). Set at pair time.

    init(
        id: UUID = UUID(),
        createdAt: Date = .init(),
        partnerAId: String? = nil,
        partnerBId: String? = nil,
        partnerADisplayName: String? = nil,
        partnerBDisplayName: String? = nil,
        pairingStatus: PairingStatus = .solo,
        weekStartsOn: Weekday = .monday,
        myPublicKey: Data = Data(),
        partnerPublicKey: Data? = nil,
        unpairedAt: Date? = nil,
        iAmPartnerA: Bool = true
    ) {
        self.id = id
        self.createdAt = createdAt
        self.partnerAId = partnerAId
        self.partnerBId = partnerBId
        self.partnerADisplayName = partnerADisplayName
        self.partnerBDisplayName = partnerBDisplayName
        self.pairingStatusRaw = pairingStatus.rawValue
        self.weekStartsOnRaw = weekStartsOn.rawValue
        self.myPublicKey = myPublicKey
        self.partnerPublicKey = partnerPublicKey
        self.unpairedAt = unpairedAt
        self.iAmPartnerA = iAmPartnerA
    }

    var pairingStatus: PairingStatus {
        get { PairingStatus(rawValue: pairingStatusRaw) ?? .solo }
        set { pairingStatusRaw = newValue.rawValue }
    }

    var weekStartsOn: Weekday {
        get { Weekday(rawValue: weekStartsOnRaw) ?? .monday }
        set { weekStartsOnRaw = newValue.rawValue }
    }
}
