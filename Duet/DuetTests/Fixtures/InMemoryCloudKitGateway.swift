@testable import Duet
import CloudKit
import Foundation

/// Thread-safe in-memory stand-in for CloudKitGateway.
/// Configure error injection by setting the `*Error` properties; errors fire once
/// and then clear (so retry-success scenarios work out of the box).
actor InMemoryCloudKitGateway: CloudKitGateway {
    struct Call: Equatable {
        let name: String
        let arg: String?
    }

    // State
    private var zoneCreated = false
    private var share: CKShare?
    private var shareURL: URL?
    private(set) var manualCodes: [String: ManualCodeEntry] = [:]
    private(set) var subscribedZones: Set<CKRecordZone.ID> = []
    private(set) var partnershipSnapshot: SharedPartnershipSnapshot?

    // Error injection (one-shot; cleared after firing)
    var accountStatusToReturn: CKAccountStatus = .available
    var ensureZoneErrorQueue: [GatewayError] = []
    var createShareErrorQueue: [GatewayError] = []
    var acceptShareErrorQueue: [GatewayError] = []
    var publishManualCodeErrorQueue: [GatewayError] = []
    var resolveManualCodeErrorQueue: [GatewayError] = []

    // Call log
    private(set) var calls: [Call] = []

    // Test helpers
    func preSeedShare(url: URL) {
        self.shareURL = url
        let metadata = CKShare(recordZoneID: CKRecordZone.ID(zoneName: PairingConstants.sharedZoneName))
        self.share = metadata
    }
    func preSeedManualCode(_ entry: ManualCodeEntry) {
        self.manualCodes[entry.code] = entry
    }
    func preSeedSharedPartnership(_ snapshot: SharedPartnershipSnapshot) {
        self.partnershipSnapshot = snapshot
    }
    func setAccountStatus(_ status: CKAccountStatus) { accountStatusToReturn = status }
    func enqueueEnsureZoneError(_ e: GatewayError) { ensureZoneErrorQueue.append(e) }
    func enqueueCreateShareError(_ e: GatewayError) { createShareErrorQueue.append(e) }
    func enqueueAcceptShareError(_ e: GatewayError) { acceptShareErrorQueue.append(e) }
    func enqueuePublishManualCodeError(_ e: GatewayError) { publishManualCodeErrorQueue.append(e) }
    func enqueueResolveManualCodeError(_ e: GatewayError) { resolveManualCodeErrorQueue.append(e) }

    // MARK: - CloudKitGateway
    func accountStatus() async throws -> CKAccountStatus {
        calls.append(Call(name: "accountStatus", arg: nil))
        return accountStatusToReturn
    }

    func ensureSharedZone() async throws -> CKRecordZone.ID {
        calls.append(Call(name: "ensureSharedZone", arg: nil))
        if let err = ensureZoneErrorQueue.first { ensureZoneErrorQueue.removeFirst(); throw err }
        zoneCreated = true
        return CKRecordZone.ID(zoneName: PairingConstants.sharedZoneName)
    }

    func createShare(rootRecordID: CKRecord.ID) async throws -> (share: CKShare, shareURL: URL) {
        calls.append(Call(name: "createShare", arg: rootRecordID.recordName))
        if let err = createShareErrorQueue.first { createShareErrorQueue.removeFirst(); throw err }
        let s = CKShare(recordZoneID: rootRecordID.zoneID)
        let u = URL(string: "https://www.icloud.com/share/\(UUID().uuidString)")!
        self.share = s
        self.shareURL = u
        return (s, u)
    }

    func acceptShare(metadata: CKShare.Metadata) async throws -> CKShare {
        calls.append(Call(name: "acceptShare", arg: nil))
        if let err = acceptShareErrorQueue.first { acceptShareErrorQueue.removeFirst(); throw err }
        let s = CKShare(recordZoneID: CKRecordZone.ID(zoneName: PairingConstants.sharedZoneName))
        self.share = s
        return s
    }

    func acceptShareByURL(_ shareURL: URL) async throws -> CKShare {
        calls.append(Call(name: "acceptShareByURL", arg: shareURL.absoluteString))
        if let err = acceptShareErrorQueue.first { acceptShareErrorQueue.removeFirst(); throw err }
        let s = CKShare(recordZoneID: CKRecordZone.ID(zoneName: PairingConstants.sharedZoneName))
        self.share = s
        return s
    }

    func fetchExistingShare(rootRecordID: CKRecord.ID) async throws -> CKShare? {
        calls.append(Call(name: "fetchExistingShare", arg: rootRecordID.recordName))
        return share
    }

    func deleteShare(rootRecordID: CKRecord.ID) async throws {
        calls.append(Call(name: "deleteShare", arg: rootRecordID.recordName))
        share = nil
        shareURL = nil
    }

    func deleteRootRecord(rootRecordID: CKRecord.ID) async throws {
        calls.append(Call(name: "deleteRootRecord", arg: rootRecordID.recordName))
        // No-op — in-memory gateway doesn't model root record persistence.
    }

    func publishManualCode(_ entry: ManualCodeEntry) async throws {
        calls.append(Call(name: "publishManualCode", arg: entry.code))
        if let err = publishManualCodeErrorQueue.first { publishManualCodeErrorQueue.removeFirst(); throw err }
        manualCodes[entry.code] = entry
    }

    func resolveManualCode(_ code: String) async throws -> URL {
        calls.append(Call(name: "resolveManualCode", arg: code))
        if let err = resolveManualCodeErrorQueue.first { resolveManualCodeErrorQueue.removeFirst(); throw err }
        guard let entry = manualCodes[code] else { throw GatewayError.manualCodeNotFound }
        if entry.expiresAt < Date() { throw GatewayError.manualCodeExpired }
        return entry.shareURL
    }

    func deleteManualCode(_ code: String) async throws {
        calls.append(Call(name: "deleteManualCode", arg: code))
        manualCodes.removeValue(forKey: code)
    }

    func subscribeToZoneChanges(zoneID: CKRecordZone.ID) async throws {
        calls.append(Call(name: "subscribeToZoneChanges", arg: zoneID.zoneName))
        subscribedZones.insert(zoneID)
    }

    func fetchSharedPartnershipSnapshot() async throws -> SharedPartnershipSnapshot? {
        calls.append(Call(name: "fetchSharedPartnershipSnapshot", arg: nil))
        return partnershipSnapshot
    }

    func fetchSharedPartnershipSnapshotAsAcceptor() async throws -> SharedPartnershipSnapshot? {
        calls.append(Call(name: "fetchSharedPartnershipSnapshotAsAcceptor", arg: nil))
        return partnershipSnapshot
    }

    func writeMyDisplayName(_ name: String, asPartnerA: Bool) async throws {
        calls.append(Call(name: "writeMyDisplayName", arg: name))
        let current = partnershipSnapshot ?? SharedPartnershipSnapshot(
            partnerADisplayName: nil, partnerBDisplayName: nil, createdAt: Date()
        )
        partnershipSnapshot = SharedPartnershipSnapshot(
            partnerADisplayName: asPartnerA ? name : current.partnerADisplayName,
            partnerBDisplayName: asPartnerA ? current.partnerBDisplayName : name,
            createdAt: current.createdAt,
            partnerAPublicKey: current.partnerAPublicKey,
            partnerBPublicKey: current.partnerBPublicKey
        )
    }

    func writeMyPublicKey(_ key: Data, asPartnerA: Bool) async throws {
        calls.append(Call(name: "writeMyPublicKey", arg: nil))
        let current = partnershipSnapshot ?? SharedPartnershipSnapshot(
            partnerADisplayName: nil, partnerBDisplayName: nil, createdAt: Date()
        )
        partnershipSnapshot = SharedPartnershipSnapshot(
            partnerADisplayName: current.partnerADisplayName,
            partnerBDisplayName: current.partnerBDisplayName,
            createdAt: current.createdAt,
            partnerAPublicKey: asPartnerA ? key : current.partnerAPublicKey,
            partnerBPublicKey: asPartnerA ? current.partnerBPublicKey : key
        )
    }

    // MARK: - Acceptor handshake (public DB stubs)

    private var acceptorHandshakes: [String: (name: String, publicKey: Data)] = [:]

    func acceptorHandshakeKey(for shareURL: URL) -> String { "ah-\(shareURL.lastPathComponent.prefix(40))" }

    func publishAcceptorHandshake(key: String, name: String, publicKey: Data) async throws {
        calls.append(Call(name: "publishAcceptorHandshake", arg: key))
        acceptorHandshakes[key] = (name, publicKey)
    }

    func fetchAcceptorHandshake(key: String) async throws -> (name: String?, publicKey: Data?)? {
        calls.append(Call(name: "fetchAcceptorHandshake", arg: key))
        guard let h = acceptorHandshakes[key] else { return nil }
        return (h.name, h.publicKey)
    }

    func deleteAcceptorHandshake(key: String) async throws {
        calls.append(Call(name: "deleteAcceptorHandshake", arg: key))
        acceptorHandshakes.removeValue(forKey: key)
    }

    // Test helper — directly sets the shared partnership snapshot.
    func setSnapshot(_ snapshot: SharedPartnershipSnapshot) {
        partnershipSnapshot = snapshot
    }
}
