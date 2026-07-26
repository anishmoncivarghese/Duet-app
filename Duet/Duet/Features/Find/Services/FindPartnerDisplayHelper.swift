import Foundation

/// What the Find map/panel should show for the partner, given their latest fetched
/// location record (or none yet). Pure and testable, mirroring FindCameraHelper's style
/// (2026-07-03 Find map framing feature).
enum FindPartnerDisplayState: Equatable {
    case searching                    // no record fetched yet
    case sharingOff                   // partner has turned their sharing off
    case showingLocation(LocationEnv) // normal — show pin, distance, battery, etc.

    static func == (lhs: FindPartnerDisplayState, rhs: FindPartnerDisplayState) -> Bool {
        switch (lhs, rhs) {
        case (.searching, .searching), (.sharingOff, .sharingOff):
            return true
        case let (.showingLocation(a), .showingLocation(b)):
            return a.userRecordName == b.userRecordName && a.updatedAt == b.updatedAt
        default:
            return false
        }
    }
}

enum FindPartnerDisplayHelper {
    static func state(for location: LocationEnv?) -> FindPartnerDisplayState {
        guard let location else { return .searching }
        guard location.sharingEnabled else { return .sharingOff }
        return .showingLocation(location)
    }
}
