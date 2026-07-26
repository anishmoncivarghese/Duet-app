import CloudKit
import Foundation

struct ManualCodeEntry: Equatable, Sendable {
    let code: String
    let shareURL: URL
    let createdAt: Date
    let expiresAt: Date
}

enum GatewayError: Error, Equatable, Sendable {
    case manualCodeNotFound
    case manualCodeExpired
    case zoneNotFound
    case shareNotFound
    case wrapped(code: CKError.Code, description: String)
}

/// The single boundary between the Pairing feature and CloudKit.
/// All methods are async and propagate `GatewayError` (or CK-wrapped variants).
protocol CloudKitGateway: Sendable {
    func accountStatus() async throws -> CKAccountStatus
    func ensureSharedZone() async throws -> CKRecordZone.ID
    func createShare(rootRecordID: CKRecord.ID) async throws -> (share: CKShare, shareURL: URL)
    func acceptShare(metadata: CKShare.Metadata) async throws -> CKShare
    /// Resolves the given shareURL to metadata and accepts it. Used by the URL-based paths
    /// (QR scan, photo decode, manual code) where we only have the URL, not pre-fetched metadata.
    func acceptShareByURL(_ shareURL: URL) async throws -> CKShare
    /// Looks up the CKShare attached to the given root record by following
    /// `record.share`. Returns nil if the root or share doesn't exist.
    /// Avoids the broken query against `cloudkit.share` (system type isn't queryable
    /// by default, which silently breaks adopt-on-reinvite paths).
    func fetchExistingShare(rootRecordID: CKRecord.ID) async throws -> CKShare?
    func deleteShare(rootRecordID: CKRecord.ID) async throws
    /// Deletes the root Partnership record (and any attached share) — used on cancel/retry
    /// to fully reset CloudKit state so a fresh createShare call won't hit serverRecordChanged.
    func deleteRootRecord(rootRecordID: CKRecord.ID) async throws
    func publishManualCode(_ entry: ManualCodeEntry) async throws
    func resolveManualCode(_ code: String) async throws -> URL
    func deleteManualCode(_ code: String) async throws
    func subscribeToZoneChanges(zoneID: CKRecordZone.ID) async throws
    /// Reads the shared-zone Partnership record and returns partner display name, if set.
    func fetchSharedPartnershipSnapshot() async throws -> SharedPartnershipSnapshot?
    /// Acceptor-only variant: skips the privateDB probe entirely to avoid returning a
    /// stale record from a previous session where this device was the inviter.
    func fetchSharedPartnershipSnapshotAsAcceptor() async throws -> SharedPartnershipSnapshot?
    /// Writes the caller's display name onto the shared-zone Partnership record.
    func writeMyDisplayName(_ name: String, asPartnerA: Bool) async throws
    /// Writes the caller's public key onto the shared-zone Partnership record.
    func writeMyPublicKey(_ key: Data, asPartnerA: Bool) async throws

    // MARK: - Acceptor handshake (public DB)
    // The acceptor cannot modify the share root record (CloudKit owner-only restriction).
    // These three methods exchange the acceptor's name + public key through the public DB.

    /// Derives a stable record-name key from the share URL — same for inviter and acceptor.
    func acceptorHandshakeKey(for shareURL: URL) -> String
    /// Acceptor writes their display name and public key to the public DB.
    func publishAcceptorHandshake(key: String, name: String, publicKey: Data) async throws
    /// Inviter reads the acceptor's handshake. Returns nil if not yet published.
    func fetchAcceptorHandshake(key: String) async throws -> (name: String?, publicKey: Data?)?
    /// Inviter deletes the handshake record after reading it.
    func deleteAcceptorHandshake(key: String) async throws

    /// Hard server-side teardown for "Start fresh — delete my data": deletes the iCloud
    /// copies — the NSPersistentCloudKitContainer `.automatic` mirror zone (which holds the
    /// `CD_Partnership` mirror + all `CD_*` records) AND the custom shared pairing zone — so
    /// a fresh reinstall can't re-download a stale partnership and break re-pairing.
    func purgeAllCloudKitData() async
}

extension CloudKitGateway {
    /// Default no-op so test fakes don't need a CloudKit-zone implementation;
    /// `LiveCloudKitGateway` overrides this with the real teardown.
    func purgeAllCloudKitData() async {}
}

struct SharedPartnershipSnapshot: Equatable, Sendable {
    let partnerADisplayName: String?
    let partnerBDisplayName: String?
    let createdAt: Date
    let partnerAPublicKey: Data?
    let partnerBPublicKey: Data?
    /// The iCloud record name of the zone's owner (= inviter). Populated by the
    /// acceptor-side snapshot fetch so `buildMessagingCoordinator` can construct the
    /// correct `sharedDB` zone ID (which requires the inviter's ownerName, not __defaultOwner__).
    let zoneOwnerName: String?

    init(
        partnerADisplayName: String?,
        partnerBDisplayName: String?,
        createdAt: Date,
        partnerAPublicKey: Data? = nil,
        partnerBPublicKey: Data? = nil,
        zoneOwnerName: String? = nil
    ) {
        self.partnerADisplayName = partnerADisplayName
        self.partnerBDisplayName = partnerBDisplayName
        self.createdAt = createdAt
        self.partnerAPublicKey = partnerAPublicKey
        self.partnerBPublicKey = partnerBPublicKey
        self.zoneOwnerName = zoneOwnerName
    }
}
