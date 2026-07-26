import Foundation

/// Derives the per-partner public-DB ping slot keys for calendar notifications.
///
/// Matches the messaging ping convention (`MessagingCoordinator.swift`): each device
/// SUBSCRIBES to its own letter's slot and WRITES to the partner's letter's slot, both
/// namespaced by the shared zone owner's record name so both phones derive identical keys
/// without any extra handshake.
enum CalendarPingSlots {
    static func mySlot(iAmPartnerA: Bool, zoneOwner: String) -> String {
        "duet-calping-\(iAmPartnerA ? "a" : "b")-\(zoneOwner)"
    }
    static func partnerSlot(iAmPartnerA: Bool, zoneOwner: String) -> String {
        "duet-calping-\(iAmPartnerA ? "b" : "a")-\(zoneOwner)"
    }
}
