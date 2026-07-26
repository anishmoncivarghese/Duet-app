// swiftlint:disable file_length identifier_name type_body_length
import CloudKit
import CryptoKit
import Foundation
import Observation
import OSLog
import SwiftData

// MARK: - Sleeper abstraction (test-injectable)

protocol Sleeper: Sendable {
    func sleep(seconds: TimeInterval) async
}

struct RealSleeper: Sleeper {
    func sleep(seconds: TimeInterval) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}

struct NoSleepSleeper: Sleeper {
    func sleep(seconds: TimeInterval) async { /* no-op */ }
}

// MARK: - PairingCoordinator

/// Ledger of server-side effects that a single `beginInvite` has produced so far.
/// `cancel()` reads this to decide what to tear down — independent of local `pairingStatus`,
/// so a cancel that lands mid-flight still cleans up.
private struct InviteEffects {
    var zoneEnsured = false
    var rootRecordID: CKRecord.ID?
    var shareCreated = false
    var manualCode: String?
}

/// Non-Observable ref-type bag holding in-flight invite bookkeeping so these fields
/// don't become part of `PairingCoordinator`'s observation graph (the @Observable macro
/// otherwise generates tracking code for `Task<Void, Never>?` / `CKRecord.ID?` fields that
/// conflicts with SwiftData + Observation during a `modelContext.fetch`).
@MainActor
private final class InviteBookkeeping {
    var generation: UInt64 = 0
    var inviteTask: Task<Void, Never>?
    var cleanupTask: Task<Void, Never>?
    var pending: InviteEffects?
    /// Acceptor's own display name captured in `acceptShareURL` / `handleAcceptedShareMetadata`
    /// BEFORE `iAmPartnerA` is flipped to false. Needed because `finalizeAsAcceptor` runs
    /// later (from the view) and by then can't tell which field the name was in pre-flip:
    /// first-time acceptors have it in `partnerADisplayName`; re-pair acceptors have it in
    /// `partnerBDisplayName` (written there by a previous `updateMyDisplayName` call).
    var pendingAcceptorName: String?
    /// Share URL captured in acceptShareURL / handleAcceptedShareMetadata so
    /// finalizeAsAcceptor can derive the acceptor-handshake public-DB key.
    var pendingAcceptorShareURL: URL?
}

/// Outcome of an attempted display-name save. Local SwiftData write is always
/// performed before any cloud call, so any failure case still implies the user
/// sees their new name on this device — only the partner-side propagation failed.
enum SaveResult: Sendable {
    case ok
    /// PairingShare record couldn't be located in CloudKit. Usually means the
    /// share was deleted or never propagated; user-visible recovery is to unpair
    /// and re-pair.
    case shareNotFound
    /// Cloud write failed because of network unavailability or DNS-style failures.
    /// Retry once back online.
    case offline
    /// Any other CloudKit error (schema mismatch, account issue, server outage).
    case cloudFailed(Error)
}

@MainActor
@Observable
final class PairingCoordinator {
    private(set) var phase: PairingPhase = .idle

    private let gateway: CloudKitGateway
    private let modelContext: ModelContext
    private let sleeper: Sleeper
    private let keychain: KeychainStoring
    /// The ubiquity-token probe used by preflight. Defaults to the real
    /// FileManager check; tests inject `{ true }` because simulator runs
    /// have no iCloud account and the real probe always returns nil there.
    private let hasUbiquityToken: () -> Bool
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "pairing")

    // Race-prevention plumbing lives in a separate ref-type so the observation graph
    // stays clean. Every call to `beginInvite` bumps `invites.generation`; any state
    // mutation inside an in-flight invite is gated on `gen == invites.generation`, so a
    // cancel can't be overwritten by a late-returning network call.
    private let invites = InviteBookkeeping()

    init(
        gateway: CloudKitGateway,
        modelContext: ModelContext,
        sleeper: Sleeper = RealSleeper(),
        keychain: KeychainStoring = KeychainStore(),
        hasUbiquityToken: @escaping () -> Bool = { FileManager.default.ubiquityIdentityToken != nil }
    ) {
        self.gateway = gateway
        self.modelContext = modelContext
        self.sleeper = sleeper
        self.keychain = keychain
        self.hasUbiquityToken = hasUbiquityToken
    }

    // MARK: - Preflight + cancel

    func beginPairing() async {
        transition(to: .preflight)
        do {
            let status = try await gateway.accountStatus()
            let hasDrive = hasUbiquityToken()
            let readiness = ICloudReadiness.from(accountStatus: status, hasUbiquityToken: hasDrive)
            guard readiness == .ready else {
                return fail(with: .iCloudNotReady(readiness))
            }
            transition(to: .choosingRole)
        } catch {
            logger.error("preflight failed: \(String(describing: error))")
            fail(with: .unknown("preflight"))
        }
    }

    func cancel() async {
        // Bump generation + cancel in-flight invite Task so any late returns are no-ops.
        invites.generation &+= 1
        invites.inviteTask?.cancel()
        invites.inviteTask = nil
        let effects = invites.pending
        invites.pending = nil

        // Snap local state immediately for snappy UI dismiss.
        let oldPhase = phase
        let p = ensureLocalPartnership()
        if p.pairingStatus == .pending {
            p.pairingStatus = .solo
            p.unpairedAt = nil
            try? modelContext.save()
        }
        phase = .idle

        // Background cleanup, serialized behind any prior cleanup so a rapid
        // cancel → beginInvite doesn't race its own teardown.
        let gw = gateway
        let prior = invites.cleanupTask
        invites.cleanupTask = Task { @MainActor in
            _ = await prior?.value

            // Ledger-driven cleanup: delete exactly what was created, regardless of phase.
            if let effects {
                if let code = effects.manualCode {
                    try? await gw.deleteManualCode(code)
                }
                if effects.shareCreated, let rid = effects.rootRecordID {
                    try? await gw.deleteShare(rootRecordID: rid)
                }
                if let rid = effects.rootRecordID {
                    try? await gw.deleteRootRecord(rootRecordID: rid)
                }
            } else if case .inviting(let state) = oldPhase {
                // Fallback when ledger is missing but we know we reached .inviting.
                try? await gw.deleteManualCode(state.manualCode)
                let zoneID = CKRecordZone.ID(zoneName: PairingConstants.sharedZoneName)
                let rootID = CKRecord.ID(
                    recordName: PairingConstants.pairingShareRootRecordName,
                    zoneID: zoneID
                )
                try? await gw.deleteShare(rootRecordID: rootID)
                try? await gw.deleteRootRecord(rootRecordID: rootID)
            }
        }
    }

    /// Unrecoverable wipe for the "Unpair permanently" button on the unpaired view.
    /// Cleans up the share + root record + local pending state and returns the partnership to .solo.
    func unpairPermanently() async {
        let p = ensureLocalPartnership()
        let rootID = CKRecord.ID(
            recordName: PairingConstants.pairingShareRootRecordName,
            zoneID: CKRecordZone.ID(zoneName: PairingConstants.sharedZoneName)
        )
        try? await gateway.deleteShare(rootRecordID: rootID)
        try? await gateway.deleteRootRecord(rootRecordID: rootID)
        // Preserve the user's own name (lives in A or B depending on prior role) then
        // reset role to A so beginInvite always reads partnerADisplayName on next pair.
        let myName = p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName
        p.pairingStatus = .solo
        p.unpairedAt = nil
        p.iAmPartnerA = true
        p.partnerADisplayName = myName
        p.partnerBDisplayName = nil
        p.partnerAId = nil
        p.partnerBId = nil
        p.partnerPublicKey = nil
        // Clear Keychain keys so the next pair generates a fresh keypair under
        // the current access group. Without this, stale keys from a previous
        // access group survive unpair and block buildMessagingCoordinator.
        try? keychain.deleteAll()
        try? modelContext.save()
        phase = .idle
    }

    /// Server-side teardown for "Start fresh — delete my data". Deletes the share + root,
    /// then the iCloud zones (the `.automatic` mirror that holds the `CD_Partnership` copy,
    /// and the shared "Duet" zone). MUST be called AFTER `SharedDataPurge.purgeLocal` so the
    /// CloudKit container has no local data left to re-upload into a fresh zone. Without this,
    /// a reinstall re-downloads the stale active partnership and re-pairing fails
    /// ("already paired" on the acceptor; first-QR bounce on the inviter). See issues.md.
    func purgeAllServerData() async {
        let rootID = CKRecord.ID(
            recordName: PairingConstants.pairingShareRootRecordName,
            zoneID: CKRecordZone.ID(zoneName: PairingConstants.sharedZoneName)
        )
        try? await gateway.deleteShare(rootRecordID: rootID)
        try? await gateway.deleteRootRecord(rootRecordID: rootID)
        await gateway.purgeAllCloudKitData()
    }

    // MARK: - Pairing name step

    /// The user's own display name from the local Partnership, role-aware
    /// (inviter → partnerA, acceptor → partnerB). Empty when none. Read-only —
    /// never creates a row — so it is safe to call from a view body. Pre-fills
    /// the name field in the pairing role chooser.
    var myDisplayNameForPairing: String {
        let all = (try? modelContext.fetch(FetchDescriptor<Partnership>())) ?? []
        guard let p = all.first else { return "" }
        let own = p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName
        return (own ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Persists the confirmed pairing name into the user's own role slot BEFORE
    /// `beginInvite` / `acceptShareURL` read it, so the name typed/confirmed in
    /// the role chooser is the one that pairs. This closes the gap where an empty
    /// name (after Start-fresh or a skipped onboarding) silently paired as
    /// "Partner". Local-only; the invite + handshake flow pushes it to CloudKit.
    /// No-op on empty input so it can never clobber an existing name with blank.
    func stageMyDisplayName(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let p = ensureLocalPartnership()
        if p.iAmPartnerA { p.partnerADisplayName = trimmed } else { p.partnerBDisplayName = trimmed }
        try? modelContext.save()
    }

    // MARK: - Invite flow

    func beginInvite() async {
        guard phase == .choosingRole else { return }
        // Read the user's name from the solo Partnership (set during onboarding via
        // AppState.ensurePartnership; updated later via Edit my display name).
        let p = ensureLocalPartnership()
        // Role-aware name read: if the user was previously the acceptor (iAmPartnerA=false),
        // their own name is in partnerBDisplayName. Reading partnerADisplayName would pick up
        // the OLD partner's name instead — producing the wrong display name in the invite.
        let ownName = p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName
        let displayName = (ownName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if displayName.isEmpty {
            logger.warning("beginInvite called with empty display name — onboarding gate should prevent this")
        }
        // Show progress immediately — the CKShare creation can take 10-20s on first run.
        invites.generation &+= 1
        let gen = invites.generation
        transition(to: .connecting)

        // No await on prior cleanup: the new invite is robust against leftover state
        // (it adopts an existing share via fetchExistingShare before calling createShare),
        // so we don't need to block on possibly-slow cleanup CK calls.
        let task = Task { @MainActor in
            guard !Task.isCancelled, gen == self.invites.generation else { return }
            await self.runInvite(displayName: displayName, gen: gen)
        }
        invites.inviteTask = task
        await task.value
    }

    // swiftlint:disable:next function_body_length
    private func runInvite(displayName: String, gen: UInt64) async {
        var effects = InviteEffects()
        invites.pending = effects
        PairDiagLog.log("🔑PAIR invite START name=\(displayName) gen=\(gen)")
        do {
            let zoneID = try await withRetry(retryOn: [.zoneBusy, .networkUnavailable, .networkFailure]) {
                try await self.gateway.ensureSharedZone()
            }
            try Task.checkCancellation()
            guard gen == invites.generation else { return }
            effects.zoneEnsured = true
            invites.pending = effects
            PairDiagLog.log("🔑PAIR invite: shared zone ensured")

            let partnership = ensureLocalPartnership()
            partnership.iAmPartnerA = true       // inviter is partner A
            try ensureKeypairAndStamp()          // C18: partnership now exists, stamp key on it

            // Write inviter's public key to the shared zone so the acceptor can read it.
            try? await gateway.writeMyPublicKey(ensureLocalPartnership().myPublicKey, asPartnerA: true)

            // Fixed recordName for the share root — distinct from the local SwiftData
            // Partnership UUID so we don't collide with the SwiftData-managed schema.
            let rootID = CKRecord.ID(
                recordName: PairingConstants.pairingShareRootRecordName,
                zoneID: zoneID
            )
            effects.rootRecordID = rootID
            invites.pending = effects

            // CRITICAL: delete any existing share + root before creating a new one.
            // The acceptor-handshake record key is derived from the share URL ("resp-XXXXX").
            // If createShare ADOPTS an existing share, the URL is unchanged → same key every pair.
            // The public DB record under that key is owned by whoever first created it (the first
            // acceptor). CloudKit enforces creator-only writes: every subsequent acceptor's
            // publishAcceptorHandshake call silently fails with permissionFailure, so the record
            // stays locked with the first acceptor's name and key — the inviter reads stale data
            // from the original pair indefinitely regardless of how many new pairs are attempted.
            // Deleting the old share forces createShare to produce a FRESH URL → fresh key →
            // new record the current acceptor owns and can write. deleteShare comes first so
            // fetchExistingShare can still follow the root record's .share reference.
            // Use try (not try?) so a network failure here surfaces as a pairing error
            // rather than silently leaving the old share in place. If deleteShare fails and
            // createShare reuses the stale URL, the handshake key is unchanged → the old
            // acceptor's record is still the owner → publishAcceptorHandshake fails silently
            // → inviter reads stale name/key forever. Better to show a retry error.
            try Task.checkCancellation()
            guard gen == invites.generation else { return }

            // Self-heals past leftover share/zone state from a prior pair — or a reinstall
            // that re-synced stale CloudKit data — by retrying once internally instead of
            // bouncing the user to onboarding (automates the "tap Generate QR again" they
            // do manually today). deleteShare/deleteRootRecord happen inside.
            let shareURL: URL = try await createShareSelfHealing(rootID: rootID)
            try Task.checkCancellation()
            guard gen == invites.generation else { return }
            effects.shareCreated = true
            invites.pending = effects
            PairDiagLog.log("🔑PAIR invite: CKShare created — QR ready")

            let code = ManualCode.derive(from: shareURL).value
            let now = Date()
            try? await gateway.publishManualCode(
                ManualCodeEntry(code: code, shareURL: shareURL, createdAt: now,
                                expiresAt: now.addingTimeInterval(PairingConstants.manualCodeTTL))
            )
            try Task.checkCancellation()
            guard gen == invites.generation else { return }
            effects.manualCode = code
            invites.pending = effects

            partnership.partnerADisplayName = displayName
            partnership.partnerBDisplayName = nil   // clear stale partner name from any previous session
            // Clear the stale partner key so buildMessagingCoordinator cannot succeed until
            // the handshake retry loop sets the fresh key. Without this, the old key from the
            // previous pair is still present, needsRetry stays false (non-nil key + non-empty
            // stale name from snapshot), and the coordinator is built with wrong ECDH material.
            partnership.partnerPublicKey = nil
            // Persist the handshake key so finalizeAsInviter can read it even in the
            // recovery path (app killed → phase resets to .idle, in-memory state is gone).
            partnership.pendingHandshakeKey = gateway.acceptorHandshakeKey(for: shareURL)
            partnership.pairingStatus = .pending
            try? modelContext.save()
            try? await gateway.writeMyDisplayName(displayName, asPartnerA: true)
            // Re-write the public key here as well — the share root may have just been created
            // (createShare seeds it with empty Data()), so this is the first valid write.
            try? await gateway.writeMyPublicKey(ensureLocalPartnership().myPublicKey, asPartnerA: true)
            // Clear the B-side CloudKit fields from any previous pair. The root record is
            // reused across pairs ("pair-root" is a fixed record name), so old B-side values
            // persist in CloudKit. refreshSharedSnapshot would read them (e.g. "Teenu5") and
            // clobber the handshake-set name from the current pair.
            try? await gateway.writeMyDisplayName("", asPartnerA: false)
            try? await gateway.writeMyPublicKey(Data(), asPartnerA: false)
            guard gen == invites.generation else { return }
            PairDiagLog.log("🔑PAIR invite: QR displayed — waiting for partner to scan")
            phase = .inviting(InviteState(shareURL: shareURL, manualCode: code))
        } catch is CancellationError {
            return       // cancel() already handled state reset + cleanup
        } catch let gwe as GatewayError {
            logger.error("beginInvite GatewayError: \(String(describing: gwe), privacy: .public)")
            PairDiagLog.log("🔑PAIR invite FAILED GatewayError: \(String(describing: gwe))")
            guard gen == invites.generation else { return }
            fail(with: map(gwe))
        } catch let pe as PairingError {
            logger.error("beginInvite PairingError: \(String(describing: pe), privacy: .public)")
            PairDiagLog.log("🔑PAIR invite FAILED PairingError: \(String(describing: pe))")
            guard gen == invites.generation else { return }
            fail(with: pe)
        } catch let kse as KeychainStoreError {
            logger.error("beginInvite KeychainStoreError: \(String(describing: kse), privacy: .public)")
            PairDiagLog.log("🔑PAIR invite FAILED keychain: \(String(describing: kse))")
            guard gen == invites.generation else { return }
            fail(with: .unknown("keychain \(String(describing: kse))"))
        } catch {
            logger.error("beginInvite unknown: \(String(describing: error), privacy: .public)")
            PairDiagLog.log("🔑PAIR invite FAILED unknown: \(String(describing: error))")
            guard gen == invites.generation else { return }
            fail(with: .unknown("beginInvite \(String(describing: error))"))
        }
    }

    /// Deletes any leftover share+root then creates a fresh share; if the first attempt
    /// throws (CK31 referenceViolation / serverRecordChanged / stale zone from a prior pair
    /// or a reinstall that re-synced stale data), the failed `deleteRootRecord` has already
    /// purged the zone — so we re-ensure the zone and retry ONCE before giving up. This is
    /// the inviter-side self-heal: the QR generates on the FIRST tap instead of bouncing the
    /// user back to onboarding.
    private func createShareSelfHealing(rootID: CKRecord.ID) async throws -> URL {
        func attempt() async throws -> URL {
            try await gateway.deleteShare(rootRecordID: rootID)
            try await gateway.deleteRootRecord(rootRecordID: rootID)
            return try await createShareWithAutoRegen(rootID: rootID)
        }
        do {
            return try await attempt()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            logger.info("createShare self-heal retry after: \(String(describing: error), privacy: .public)")
            _ = try await gateway.ensureSharedZone()   // recreate the zone the failed attempt purged
            return try await attempt()
        }
    }

    private func createShareWithAutoRegen(rootID: CKRecord.ID) async throws -> URL {
        do {
            let (_, url) = try await withRetry(retryOn: [.zoneBusy, .networkUnavailable, .networkFailure]) {
                try await self.gateway.createShare(rootRecordID: rootID)
            }
            return url
        } catch let gwe as GatewayError where map(gwe) == .shareTokenStale {
            logger.info("share token stale — regenerating once")
            let (_, url) = try await self.gateway.createShare(rootRecordID: rootID)
            return url
        }
    }

    // MARK: - Scan / code-entry / submit

    func beginScan() async {
        guard case .choosingRole = phase else { return }
        PairDiagLog.log("🔑PAIR scan START — opening QR scanner")
        transition(to: .scanning)
    }

    func beginCodeEntry() async {
        guard phase == .choosingRole || phase == .scanning else { return }
        transition(to: .enteringCode)
    }

    func submitCode(_ raw: String) async {
        guard phase == .enteringCode else { return }
        let code = ManualCode.normalize(raw)
        guard code.count == PairingConstants.manualCodeLength else {
            return fail(with: .manualCodeNotFound)
        }
        do {
            let url = try await gateway.resolveManualCode(code)
            try await acceptShareURL(url)
        } catch let gwe as GatewayError {
            fail(with: map(gwe))
        } catch let pe as PairingError {
            fail(with: pe)
        } catch {
            fail(with: .unknown("submitCode"))
        }
    }

    private func acceptShareURL(_ shareURL: URL) async throws {
        // Remember the URL BEFORE the guard so "Unpair and continue" can re-accept the SAME
        // share after clearing a stale (resurrected) partnership — without the guard, the URL
        // would be lost and the user would have to scan again.
        invites.pendingAcceptorShareURL = shareURL
        if let guardErr = guardAgainstExistingPartnership() { throw guardErr }
        transition(to: .connecting)
        _ = try await withRetry(retryOn: [.zoneBusy, .networkUnavailable, .networkFailure, .serverRejectedRequest]) {
            try await self.gateway.acceptShareByURL(shareURL)
        }
        let p = ensureLocalPartnership()
        // Capture my name before the role flip. First-time acceptors have their name in
        // partnerADisplayName (iAmPartnerA=true default); re-pair acceptors have it in
        // partnerBDisplayName (set by updateMyDisplayName from the previous session).
        invites.pendingAcceptorName = p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName
        invites.pendingAcceptorShareURL = shareURL
        PairDiagLog.log("🔑PAIR acceptShareURL preFlip iAmA=\(p.iAmPartnerA) A=\(p.partnerADisplayName ?? "nil") B=\(p.partnerBDisplayName ?? "nil") captured=\(invites.pendingAcceptorName ?? "nil")")
        p.iAmPartnerA = false
        try? modelContext.save()
        try ensureKeypairAndStamp()       // C18: generate keypair on acceptor side too
        // Best-effort write to shared zone (fails silently — root record is owner-only).
        try? await gateway.writeMyPublicKey(ensureLocalPartnership().myPublicKey, asPartnerA: false)
        transition(to: .exchangingNames)
    }

    /// Universal-link / AirDrop entry point (iOS calls back via .onCloudKitShareAccepted).
    func handleAcceptedShareMetadata(_ metadata: CKShare.Metadata) async {
        if let guardErr = guardAgainstExistingPartnership() { return fail(with: guardErr) }
        transition(to: .connecting)
        do {
            let acceptedShare = try await withRetry(retryOn: [.zoneBusy, .networkUnavailable, .networkFailure, .serverRejectedRequest]) {
                try await self.gateway.acceptShare(metadata: metadata)
            }
            let p = ensureLocalPartnership()
            invites.pendingAcceptorName = p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName
            invites.pendingAcceptorShareURL = acceptedShare.url
            PairDiagLog.log("🔑PAIR handleAcceptedShareMetadata preFlip iAmA=\(p.iAmPartnerA) A=\(p.partnerADisplayName ?? "nil") B=\(p.partnerBDisplayName ?? "nil") captured=\(invites.pendingAcceptorName ?? "nil")")
            p.iAmPartnerA = false
            try? modelContext.save()
            try ensureKeypairAndStamp()
            // Best-effort write to shared zone (fails silently — root record is owner-only).
            try? await gateway.writeMyPublicKey(ensureLocalPartnership().myPublicKey, asPartnerA: false)
            transition(to: .exchangingNames)
        } catch let gwe as GatewayError {
            fail(with: map(gwe))
        } catch {
            fail(with: .unknown("handleAcceptedShareMetadata"))
        }
    }

    private func guardAgainstExistingPartnership() -> PairingError? {
        let existing = (try? modelContext.fetch(FetchDescriptor<Partnership>())) ?? []
        if let p = existing.first, p.pairingStatus == .active {
            let name = p.partnerBDisplayName ?? p.partnerADisplayName
            return .alreadyPairedElsewhere(partnerName: name)
        }
        return nil
    }

    // MARK: - Finalize pair (acceptor + inviter)

    func finalizeAsAcceptor() async {
        guard phase == .exchangingNames else { return }
        let p = ensureLocalPartnership()
        // Use the name captured in acceptShareURL/handleAcceptedShareMetadata BEFORE
        // the iAmPartnerA flip. That snapshot is role-aware:
        //   • first-time acceptor → was in partnerADisplayName (iAmPartnerA=true default)
        //   • re-pair acceptor    → was in partnerBDisplayName (set by prior updateMyDisplayName)
        // Without the pre-flip capture, re-pair reads partnerADisplayName which now holds
        // the inviter's name from the previous session — showing the wrong name post-pair.
        let myName: String
        if let captured = invites.pendingAcceptorName {
            myName = captured.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            myName = (p.partnerADisplayName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        PairDiagLog.log("🔑PAIR finalizeAcceptor entry myName=\(myName) capturedWasNil=\(invites.pendingAcceptorName == nil) iAmA=\(p.iAmPartnerA) A=\(p.partnerADisplayName ?? "nil") B=\(p.partnerBDisplayName ?? "nil")")
        invites.pendingAcceptorName = nil
        // Pairing succeeded — clear the cleanup ledger so cancel()-on-sheet-dismiss
        // does NOT delete the live share and root record we just accepted.
        invites.pending = nil

        // Display-name exchange via the shared-zone Partnership record is best-effort.
        // The production CloudKit schema for Partnership is asymmetric (only `CD_partner*`
        // A-side fields exist; B-side fields are missing), so writing/reading
        // `partnerBDisplayName` etc. fails with `invalidArguments` (CK 12).
        // We still complete pairing — the partner names live locally until the schema is
        // fixed. Tracked in `issues.md` 2026-04-26.
        do {
            try await gateway.writeMyDisplayName(myName, asPartnerA: false)
        } catch {
            logger.error("writeMyDisplayName(acceptor) failed (non-fatal): \(String(describing: error), privacy: .public)")
        }
        // Write acceptor's public key again to the shared zone (best-effort — owner-only).
        try? await gateway.writeMyPublicKey(ensureLocalPartnership().myPublicKey, asPartnerA: false)

        // Publish the acceptor handshake to the PUBLIC database so the inviter can read it.
        // The shared-zone root record is owner-only (CloudKit restriction), so these
        // writes always fail from the acceptor side. The public DB has no such restriction.
        if let shareURL = invites.pendingAcceptorShareURL {
            let key = gateway.acceptorHandshakeKey(for: shareURL)
            try? await gateway.publishAcceptorHandshake(
                key: key,
                name: myName,
                publicKey: ensureLocalPartnership().myPublicKey
            )
        }
        invites.pendingAcceptorShareURL = nil
        let snapshot: SharedPartnershipSnapshot? = await {
            do { return try await gateway.fetchSharedPartnershipSnapshotAsAcceptor() }
            catch {
                logger.error("fetchSharedPartnershipSnapshotAsAcceptor failed (non-fatal): \(String(describing: error), privacy: .public)")
                return nil
            }
        }()
        // Always clear partnerADisplayName before writing from snapshot.
        // Before the role flip, ensurePartnership wrote the ACCEPTOR's own name into
        // partnerADisplayName (because the role wasn't known yet). Without clearing,
        // the guard below would silently leave the acceptor's name in the inviter's slot
        // whenever the snapshot has no A-name (inviter typed nothing or CloudKit lag).
        p.partnerADisplayName = nil
        if let aName = snapshot?.partnerADisplayName, !aName.isEmpty {
            p.partnerADisplayName = aName
        }
        p.partnerBDisplayName = myName.isEmpty ? p.partnerBDisplayName : myName
        // Store the inviter's zone ownerName so buildMessagingCoordinator can use the
        // correct sharedDB zone ID (the zone is owned by the inviter, not the acceptor).
        if let owner = snapshot?.zoneOwnerName, !owner.isEmpty {
            p.partnerZoneOwnerName = owner
        }
        // Copy inviter's public key — acceptor needs it to build MessagingCoordinator.
        if let key = snapshot?.partnerAPublicKey, !key.isEmpty {
            p.partnerPublicKey = key
        }
        // Retry if the inviter's key or display name hasn't propagated yet (CloudKit lag is
        // common after zone purge / fresh pair). Both fields live on the same snapshot so
        // one retry loop handles both. partnerADisplayName missing → shows "Partner" instead
        // of the inviter's real name until delete+repair. partnerPublicKey missing → 🔒.
        if (p.partnerPublicKey ?? Data()).isEmpty || (p.partnerADisplayName ?? "").isEmpty {
            for _ in 0..<4 {
                try? await Task.sleep(for: .seconds(5))
                guard let retry = try? await gateway.fetchSharedPartnershipSnapshotAsAcceptor() else { continue }
                if (p.partnerPublicKey ?? Data()).isEmpty,
                   let key = retry.partnerAPublicKey, !key.isEmpty {
                    p.partnerPublicKey = key
                }
                if (p.partnerADisplayName ?? "").isEmpty,
                   let aName = retry.partnerADisplayName, !aName.isEmpty {
                    p.partnerADisplayName = aName
                }
                if !(p.partnerPublicKey ?? Data()).isEmpty && !(p.partnerADisplayName ?? "").isEmpty {
                    break
                }
            }
        }
        PairDiagLog.log("🔑PAIR finalizeAcceptor final snapA=\(snapshot?.partnerADisplayName ?? "nil") iAmA=\(p.iAmPartnerA) A=\(p.partnerADisplayName ?? "nil") B=\(p.partnerBDisplayName ?? "nil")")
        p.pairingStatus = .active
        do {
            try modelContext.save()
        } catch {
            logger.error("finalizeAsAcceptor save failed: \(String(describing: error), privacy: .public)")
        }
        phase = .paired(p)
    }

    /// Inviter is auto-finalized once the acceptor scans — normally push-driven from `.inviting`.
    /// Also handles a recovery path: if the inviter backgrounded/killed the app while the QR
    /// was on screen, the sheet's `.onDisappear` calls `cancel()` which resets phase to `.idle`
    /// but leaves `pairingStatus = .pending`. When the push later arrives (on relaunch or
    /// background delivery), this method detects the pending state and finalizes silently —
    /// no animation, phase stays `.idle`, and the root route picks up the active partnership.
    func finalizeAsInviter() async {
        let p = ensureLocalPartnership()
        let isRecovery = p.pairingStatus == .pending && phase == .idle
        // Read the handshake key from Partnership (persisted in beginInvite) — this
        // survives app kills / recovery paths where phase is .idle and InviteState is gone.
        // Fall back to deriving from phase state for in-progress (non-recovery) flows.
        let p0 = ensureLocalPartnership()
        var handshakeKey: String? = p0.pendingHandshakeKey.isEmpty ? nil : p0.pendingHandshakeKey
        if handshakeKey == nil, case .inviting(let state) = phase {
            handshakeKey = gateway.acceptorHandshakeKey(for: state.shareURL)
        }
        // Spurious-push guard: zone operations (purge + createShare) emit CloudKit
        // zone-change pushes that arrive on the same device and trigger this path before
        // any partner has scanned. Gate on the acceptor's public-DB handshake record —
        // it is only published by a real acceptor AFTER they scan and accept the share.
        // If it doesn't exist yet, this is a self-triggered notification; stay in .inviting.
        if let key = handshakeKey,
           (try? await gateway.fetchAcceptorHandshake(key: key)) == nil {
            logger.info("finalizeAsInviter: no acceptor handshake yet — spurious push, staying in current phase")
            return
        }
        if case .inviting = phase {
            invites.pending = nil
            transition(to: .exchangingNames)
        } else if isRecovery {
            invites.pending = nil
        } else {
            return
        }
        let snapshot: SharedPartnershipSnapshot? = await {
            do { return try await gateway.fetchSharedPartnershipSnapshot() }
            catch {
                logger.error("fetchSharedPartnershipSnapshot(inviter) failed (non-fatal): \(String(describing: error), privacy: .public)")
                return nil
            }
        }()
        // Don't overwrite my own name (partnerADisplayName) from the snapshot — it was
        // just written by beginInvite and CloudKit propagation may lag, causing the fresh
        // local value to be clobbered by the stale zone value.
        // Guard: skip B-side snapshot writes while a handshake is in flight. The root record
        // was just created with empty B-side fields (Build 46), but defense-in-depth against
        // any future path that reuses an existing root. Mirrors the same guard added to
        // refreshSharedSnapshot in build 45.
        if p.pendingHandshakeKey.isEmpty {
            if let bName = snapshot?.partnerBDisplayName, !bName.isEmpty {
                p.partnerBDisplayName = bName
            }
            if let key = snapshot?.partnerBPublicKey, !key.isEmpty {
                p.partnerPublicKey = key
            }
        }

        // Primary acceptor-data path: read from the public-DB handshake record the
        // acceptor published (avoids the CloudKit owner-only restriction on root records).
        // handshakeKey was captured above, before the phase transition.
        if let key = handshakeKey,
           let handshake = try? await gateway.fetchAcceptorHandshake(key: key) {
            if let name = handshake.name, !name.isEmpty { p.partnerBDisplayName = name }
            if let pubKey = handshake.publicKey, !pubKey.isEmpty { p.partnerPublicKey = pubKey }
            try? await gateway.deleteAcceptorHandshake(key: key)
            p.pendingHandshakeKey = ""   // consumed — clear so it isn't re-read on future launches
        }
        PairDiagLog.log("🔑PAIR finalizeInviter iAmA=\(p.iAmPartnerA) A=\(p.partnerADisplayName ?? "nil") B=\(p.partnerBDisplayName ?? "nil") snapB=\(snapshot?.partnerBDisplayName ?? "nil")")
        p.pairingStatus = .active
        try? modelContext.save()
        if !isRecovery {
            phase = .paired(p)
        }
        // Recovery: phase stays .idle; RootView re-evaluates to .tabs when it observes
        // the partnership's pairingStatus change to .active.

        // Race guard: the polling path fires finalizeAsInviter before the acceptor has
        // finished their onboarding (writeDisplayName + publishAcceptorHandshake).
        // Retry up to 4 times × 6s if the partner's name or public key is still missing.
        // Also retry if the handshake key is still unconsumed — the stale snapshot may have
        // populated partnerBDisplayName with the previous partner's name (e.g. "Teenu10"),
        // making the first two conditions false even though "Teenu11"'s handshake is pending.
        let needsRetry = (p.partnerBDisplayName ?? "").isEmpty
            || p.partnerPublicKey == nil
            || !p.pendingHandshakeKey.isEmpty
        if needsRetry {
            for _ in 0..<4 {
                try? await Task.sleep(for: .seconds(6))
                // Do NOT call refreshSharedSnapshot here — it reads the B-side CloudKit field which
                // may still hold the PREVIOUS partner's public key (e.g. Teenu11's) if the Data()
                // clear-write from beginInvite hasn't propagated yet. Setting partnerPublicKey to the
                // stale key would satisfy the old break condition and exit with wrong ECDH material.
                // The handshake (public DB) is the only authoritative source for the fresh pair.
                if let key = handshakeKey,
                   let handshake = try? await gateway.fetchAcceptorHandshake(key: key) {
                    if let name = handshake.name, !name.isEmpty { p.partnerBDisplayName = name }
                    if let pubKey = handshake.publicKey, !pubKey.isEmpty { p.partnerPublicKey = pubKey }
                    try? modelContext.save()
                    try? await gateway.deleteAcceptorHandshake(key: key)
                    p.pendingHandshakeKey = ""   // consumed — same as main path
                }
                // Break only when the handshake has been consumed (key cleared).
                // The old name/key conditions could be satisfied by stale snapshot data;
                // an empty pendingHandshakeKey is the definitive proof of correct data.
                if p.pendingHandshakeKey.isEmpty { break }
            }
        }
    }

    // MARK: - Unpair / re-invite / restore

    func unpair() async {
        let p = ensureLocalPartnership()
        let rootID = CKRecord.ID(
            recordName: PairingConstants.pairingShareRootRecordName,
            zoneID: CKRecordZone.ID(zoneName: PairingConstants.sharedZoneName)
        )
        try? await gateway.deleteShare(rootRecordID: rootID)
        try? await gateway.deleteRootRecord(rootRecordID: rootID)
        p.pairingStatus = .unpaired
        p.unpairedAt = Date()
        try? keychain.deleteAll()   // force fresh keypair on next re-pair
        try? modelContext.save()
        phase = .idle
    }

    func reinvite() async {
        let p = ensureLocalPartnership()
        guard p.pairingStatus == .unpaired,
              let unpairedAt = p.unpairedAt,
              Date().timeIntervalSince(unpairedAt) <= TimeInterval(PairingConstants.rePairWindowDays * 24 * 3600) else {
            return
        }
        p.pairingStatus = .solo
        try? modelContext.save()
        // Reset to idle so PairingFlowView.task calls beginPairing() → preflight → choosingRole.
        // Don't auto-start the invite — the role chooser lets the user decide whether to
        // show their QR (inviter) or scan the partner's QR (acceptor).
        phase = .idle
    }

    // MARK: - Display-name edit

    func updateMyDisplayName(_ name: String, asPartnerA: Bool) async -> SaveResult {
        // Local SwiftData write always happens first — partner-side cloud propagation
        // is best-effort. If the cloud write fails, the user still sees their new name
        // on this device; UI surfaces a Retry option (see EditMyNameView).
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = ensureLocalPartnership()
        if asPartnerA { p.partnerADisplayName = trimmed } else { p.partnerBDisplayName = trimmed }
        do {
            try modelContext.save()
        } catch {
            logger.error("updateMyDisplayName local save failed: \(String(describing: error), privacy: .public)")
        }
        do {
            try await gateway.writeMyDisplayName(trimmed, asPartnerA: asPartnerA)
            return .ok
        } catch let gwe as GatewayError {
            logger.error("updateMyDisplayName cloud write failed (gateway): \(String(describing: gwe), privacy: .public)")
            switch gwe {
            case .shareNotFound, .zoneNotFound:
                return .shareNotFound
            case .wrapped(let code, _):
                if code == .networkUnavailable || code == .networkFailure {
                    return .offline
                }
                return .cloudFailed(gwe)
            default:
                return .cloudFailed(gwe)
            }
        } catch {
            logger.error("updateMyDisplayName cloud write failed (other): \(String(describing: error), privacy: .public)")
            return .cloudFailed(error)
        }
    }

    /// Re-reads the shared partnership record and merges in the partner's display name
    /// (and other shared fields). Called from `YouView.task` so that when the user opens
    /// the You tab after pairing, a partner-side write that hadn't synced at finalize-time
    /// shows up. Idempotent and best-effort — never surfaces errors to the UI.
    func refreshSharedSnapshot() async {
        let snapshot: SharedPartnershipSnapshot?
        do {
            snapshot = try await gateway.fetchSharedPartnershipSnapshot()
        } catch {
            logger.error("refreshSharedSnapshot failed (non-fatal): \(String(describing: error), privacy: .public)")
            return
        }
        let p = ensureLocalPartnership()
        guard let s = snapshot else {
            // Nil snapshot is a transient CloudKit issue (CDN edge cache, zone propagation lag,
            // or a push from a different zone). Do NOT infer "partner unpairedated" — pairing is
            // permanent until the user explicitly taps Unpair. Silently return.
            logger.info("refreshSharedSnapshot: nil snapshot — transient, ignoring")
            return
        }
        // Only update the PARTNER's name from CloudKit if not already set locally.
        // The handshake (public DB) sets the correct name during pairing; the CloudKit
        // root-record value is often stale (previous session) because the acceptor can't
        // write to the root record. Overwriting a non-empty local value with a stale
        // CloudKit value causes the previous partner name to reappear.
        if p.iAmPartnerA {
            if let bName = s.partnerBDisplayName, !bName.isEmpty,
               (p.partnerBDisplayName ?? "").isEmpty {
                p.partnerBDisplayName = bName
            }
        } else {
            if let aName = s.partnerADisplayName, !aName.isEmpty,
               (p.partnerADisplayName ?? "").isEmpty {
                p.partnerADisplayName = aName
            }
        }
        if let aKey = s.partnerAPublicKey, !aKey.isEmpty {
            // Only fill the partner's key, not "my" key — this device owns its own key.
            if !p.iAmPartnerA { p.partnerPublicKey = aKey }
        }
        if let bKey = s.partnerBPublicKey, !bKey.isEmpty {
            // Only fill as last resort: handshake was consumed (key empty) AND key is still nil.
            // Never overwrite a non-nil value — the B-side CloudKit field propagates slowly and
            // often holds a previous pair's key long after the handshake set the correct one.
            // Overwriting the correct handshake key with stale snapshot data causes lock symbols
            // on every restart. On the acceptor side, pendingHandshakeKey is always "".
            if p.iAmPartnerA && p.pendingHandshakeKey.isEmpty && p.partnerPublicKey == nil {
                p.partnerPublicKey = bKey
            }
        }
        try? modelContext.save()
    }

    // MARK: - Retry from error

    func retry() async {
        guard case .error = phase else { return }
        transition(to: .choosingRole)
    }

    /// Acceptor recovery from the "You're already paired" guard: clears the stale
    /// (resurrected) partnership, then re-accepts the SAME scanned share in ONE tap — so the
    /// user never has to leave the pairing flow and unpair manually from the You tab.
    /// (`retry()` alone only returned to the role chooser, losing the scan.)
    func unpairAndContinue() async {
        let url = invites.pendingAcceptorShareURL
        await unpair()                       // sets status .unpaired → guardAgainstExistingPartnership now passes
        guard let url else {                 // no stored URL (e.g. universal-link path) → fall back
            transition(to: .choosingRole)
            return
        }
        await handleScannedShareURL(url)     // re-attempt the accept with the same share URL
    }

    // MARK: - Scan decode path

    func handleScannedShareURL(_ url: URL) async {
        guard url.absoluteString.hasPrefix("https://www.icloud.com/share/") else {
            return fail(with: .qrDecodeUnrecognized)
        }
        do {
            try await acceptShareURL(url)
        } catch let gwe as GatewayError {
            logger.error("handleScannedShareURL GatewayError: \(String(describing: gwe), privacy: .public)")
            fail(with: map(gwe))
        } catch let pe as PairingError {
            fail(with: pe)
        } catch {
            logger.error("handleScannedShareURL unknown: \(String(describing: error), privacy: .public)")
            fail(with: .unknown("scan \(String(describing: error))"))
        }
    }

    // MARK: - C18: Keypair generation + local stamp

    private func ensureKeypairAndStamp() throws {
        if (try? keychain.privateKey()) == nil {
            PairDiagLog.log("🔑PAIR ensureKeypair: no private key found — generating + storing")
            let priv = MessageCrypto.generateKeypair()
            do {
                try keychain.setPrivateKey(priv)
            } catch {
                PairDiagLog.log("🔑PAIR ensureKeypair setPrivateKey FAILED: \(String(describing: error))")
                throw error
            }
            PairDiagLog.log("🔑PAIR ensureKeypair: private key stored OK")
        } else {
            PairDiagLog.log("🔑PAIR ensureKeypair: reusing existing private key")
        }
        let priv = try keychain.privateKey()
        if let partnership = try? modelContext.fetch(FetchDescriptor<Partnership>()).first {
            partnership.myPublicKey = priv.publicKey.rawRepresentation
            try? modelContext.save()
        }
    }

    // MARK: - C19: Zone-change handler — read partner identity

    func handleZoneChangeNotification() async {
        do {
            guard let snapshot = try await gateway.fetchSharedPartnershipSnapshot() else { return }
            if let partnership = try? modelContext.fetch(FetchDescriptor<Partnership>()).first {
                let amInviter = partnership.iAmPartnerA
                if amInviter {
                    // B-side key: only fill if nil — never overwrite the handshake-set key with
                    // the stale CloudKit B-side field (same rule as refreshSharedSnapshot).
                    if let k = snapshot.partnerBPublicKey, !k.isEmpty,
                       partnership.partnerPublicKey == nil { partnership.partnerPublicKey = k }
                    // B-side name: only fill if not yet set locally (same guard as refreshSharedSnapshot).
                    if let n = snapshot.partnerBDisplayName, !n.isEmpty,
                       (partnership.partnerBDisplayName ?? "").isEmpty { partnership.partnerBDisplayName = n }
                } else {
                    if let k = snapshot.partnerAPublicKey, !k.isEmpty { partnership.partnerPublicKey = k }
                    if let n = snapshot.partnerADisplayName, !n.isEmpty { partnership.partnerADisplayName = n }
                }
                try? modelContext.save()
            }
        } catch {
            logger.error("handleZoneChangeNotification failed: \(String(describing: error))")
        }
    }

    // MARK: - Helpers

    /// Returns the local Partnership record (inserting one if none exists).
    private func ensureLocalPartnership() -> Partnership {
        let existing = try? modelContext.fetch(FetchDescriptor<Partnership>())
        if let p = existing?.first { return p }
        let p = Partnership(pairingStatus: .solo)
        modelContext.insert(p)
        try? modelContext.save()
        return p
    }

    func transition(to next: PairingPhase) {
        guard phase.canTransition(to: next) else {
            logger.error("invalid transition \(String(describing: self.phase)) → \(String(describing: next))")
            return
        }
        phase = next
    }

    func fail(with error: PairingError) {
        phase = .error(error)
    }

    /// Runs `op` up to `PairingConstants.retryBackoff.count + 1` times, sleeping between
    /// attempts on retryable errors. Non-retryable errors throw immediately.
    private func withRetry<T>(
        retryOn retryable: Set<CKError.Code>,
        _ op: () async throws -> T
    ) async throws -> T {
        var attempt = 0
        while true {
            try Task.checkCancellation()
            do {
                return try await op()
            } catch let gwe as GatewayError {
                if case .wrapped(let code, _) = gwe, retryable.contains(code),
                   attempt < PairingConstants.retryBackoff.count {
                    await sleeper.sleep(seconds: PairingConstants.retryBackoff[attempt])
                    try Task.checkCancellation()
                    attempt += 1
                    continue
                }
                throw gwe
            }
        }
    }

    private func map(_ gwe: GatewayError) -> PairingError {
        switch gwe {
        case .manualCodeNotFound: return .manualCodeNotFound
        case .manualCodeExpired: return .manualCodeExpired
        case .zoneNotFound, .shareNotFound: return .shareTokenStale
        case .wrapped(let code, _):
            switch code {
            case .networkUnavailable, .networkFailure: return .networkUnavailable
            case .zoneBusy: return .zoneBusy
            case .serverRejectedRequest: return .serverRejected
            case .alreadyShared: return .shareTokenStale
            // RecordResolveToken NOT_FOUND on share metadata fetch surfaces as `.unknownItem`.
            // Treat as stale token so the user gets a coherent message instead of a generic error.
            case .unknownItem: return .shareTokenStale
            case .notAuthenticated: return .notAuthenticated
            default: return .unknown("ck \(code.rawValue)")
            }
        }
    }

#if DEBUG
    /// Test helper — directly transitions to .exchangingNames (used by C18 keypair test).
    func beginExchangingNamesForTest() async {
        // Force phase to satisfy preconditions: idle → connecting → exchangingNames
        if phase == .idle { transition(to: .connecting) }
        if phase == .connecting {
            try? ensureKeypairAndStamp()
            transition(to: .exchangingNames)
        }
    }
#endif
}
