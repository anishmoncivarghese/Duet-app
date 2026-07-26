import Foundation

enum PairingConstants {
    static let manualCodeLength = 9
    static let manualCodeTTL: TimeInterval = 600            // 10 minutes
    static let rePairWindowDays = 30
    static let sharedZoneName = "Duet"
    static let manualCodeRecordType = "ManualPairCode"
    static let retryBackoff: [TimeInterval] = [0.5, 1.5, 4.0]
    static let sweepIntervalDays = 1                         // daily BGTask cadence

    /// Custom CKRecord type used as the share root. Distinct from SwiftData's
    /// `Partnership` (which is `NSPersistentCloudKitContainer`-managed with `CD_`-prefixed
    /// fields). We own this schema entirely so the bidirectional display-name / public-key
    /// exchange has the fields it needs.
    static let pairingShareRecordType = "PairingShare"

    /// Fixed recordName for the share root — one per user (each user's own Duet zone in
    /// privateDB). Must NOT collide with the SwiftData Partnership UUID; using a fixed
    /// non-UUID name makes that explicit.
    static let pairingShareRootRecordName = "pair-root"

}
