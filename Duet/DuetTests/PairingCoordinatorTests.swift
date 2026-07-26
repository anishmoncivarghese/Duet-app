// swiftlint:disable file_length type_body_length
@testable import Duet
import CloudKit
import CryptoKit
import Foundation
import SwiftData
import Testing

@MainActor
struct PairingCoordinatorTests {
    private func makeContext() throws -> ModelContext {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        return container.mainContext
    }

    private func makeCoordinator(
        gw: InMemoryCloudKitGateway = InMemoryCloudKitGateway(),
        keychain: KeychainStoring = InMemoryKeychain()
    ) throws -> (PairingCoordinator, InMemoryCloudKitGateway) {
        let ctx = try makeContext()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: keychain, hasUbiquityToken: { true })
        return (c, gw)
    }

    // MARK: - C1 preflight + cancel

    @Test func startsIdle() throws {
        let gw = InMemoryCloudKitGateway()
        let c = PairingCoordinator(gateway: gw, modelContext: try makeContext(), sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        #expect(c.phase == .idle)
    }

    @Test func preflightHappyPath_transitionsToChoosingRole() async throws {
        let (c, _) = try makeCoordinator()
        await c.beginPairing()
        #expect(c.phase == .choosingRole)
    }

    @Test func preflightNoAccount_surfacesError() async throws {
        let gw = InMemoryCloudKitGateway()
        await gw.setAccountStatus(.noAccount)
        let (c, _) = try makeCoordinator(gw: gw)
        await c.beginPairing()
        if case .error(let e) = c.phase, case .iCloudNotReady = e { } else {
            Issue.record("expected .iCloudNotReady error, got \(c.phase)")
        }
    }

    @Test func cancelFromChoosingRoleReturnsToIdle() async throws {
        let (c, _) = try makeCoordinator()
        await c.beginPairing()
        await c.cancel()
        #expect(c.phase == .idle)
    }

    // MARK: - C2 beginInvite

    @Test func beginInvite_createsZoneThenShareThenPublishesCode() async throws {
        let (c, gw) = try makeCoordinator()
        await c.beginPairing()
        await c.beginInvite()
        if case .inviting(let state) = c.phase {
            #expect(state.manualCode.count == PairingConstants.manualCodeLength)
            #expect(state.shareURL.absoluteString.hasPrefix("https://www.icloud.com/share/"))
        } else {
            Issue.record("expected .inviting, got \(c.phase)")
        }
        let callNames = await gw.calls.map(\.name)
        #expect(callNames.contains("ensureSharedZone"))
        #expect(callNames.contains("createShare"))
        #expect(callNames.contains("publishManualCode"))
    }

    @Test func beginInvite_persistsLocalPartnershipAsPending() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        // Pre-seed a solo Partnership with the user's onboarding name.
        let pre = Partnership(partnerADisplayName: "Anish", pairingStatus: .solo)
        ctx.insert(pre); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.beginPairing()
        await c.beginInvite()
        let fetched = try ctx.fetch(FetchDescriptor<Partnership>())
        #expect(fetched.first?.pairingStatus == .pending)
        #expect(fetched.first?.partnerADisplayName == "Anish")
    }

    @Test func beginInvite_withMissingName_fallsBackToEmptyString() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        // No pre-seeded name — exercises the defensive fallback.
        let gw = InMemoryCloudKitGateway()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.beginPairing()
        await c.beginInvite()
        if case .inviting = c.phase { } else { Issue.record("expected .inviting, got \(c.phase)") }
    }

    // MARK: - Pairing name step (stage + read own name, role-aware)

    private func makeCoordinatorWithSeed(_ seed: (ModelContext) throws -> Void) throws -> (PairingCoordinator, ModelContext) {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        try seed(ctx)
        let c = PairingCoordinator(gateway: InMemoryCloudKitGateway(), modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        return (c, ctx)
    }

    @Test func stageMyDisplayName_writesToPartnerA_whenInviterRole() throws {
        let (c, ctx) = try makeCoordinatorWithSeed { ctx in
            let p = Partnership(pairingStatus: .solo); p.iAmPartnerA = true
            ctx.insert(p); try ctx.save()
        }
        c.stageMyDisplayName("Anish")
        let p = try ctx.fetch(FetchDescriptor<Partnership>()).first
        #expect(p?.partnerADisplayName == "Anish")
        #expect(p?.partnerBDisplayName == nil)
    }

    @Test func stageMyDisplayName_writesToPartnerB_whenAcceptorRole() throws {
        let (c, ctx) = try makeCoordinatorWithSeed { ctx in
            let p = Partnership(pairingStatus: .solo); p.iAmPartnerA = false
            ctx.insert(p); try ctx.save()
        }
        c.stageMyDisplayName("Teenu")
        let p = try ctx.fetch(FetchDescriptor<Partnership>()).first
        #expect(p?.partnerBDisplayName == "Teenu")
        #expect(p?.partnerADisplayName == nil)
    }

    @Test func stageMyDisplayName_trimsWhitespace() throws {
        let (c, ctx) = try makeCoordinatorWithSeed { ctx in
            let p = Partnership(pairingStatus: .solo); p.iAmPartnerA = true
            ctx.insert(p); try ctx.save()
        }
        c.stageMyDisplayName("  Anish  ")
        #expect(try ctx.fetch(FetchDescriptor<Partnership>()).first?.partnerADisplayName == "Anish")
    }

    @Test func stageMyDisplayName_emptyIsNoOp() throws {
        let (c, ctx) = try makeCoordinatorWithSeed { ctx in
            let p = Partnership(partnerADisplayName: "Anish", pairingStatus: .solo); p.iAmPartnerA = true
            ctx.insert(p); try ctx.save()
        }
        c.stageMyDisplayName("   ")
        #expect(try ctx.fetch(FetchDescriptor<Partnership>()).first?.partnerADisplayName == "Anish")
    }

    @Test func myDisplayNameForPairing_readsRoleAwareSlot() throws {
        let (inviter, _) = try makeCoordinatorWithSeed { ctx in
            let p = Partnership(partnerADisplayName: "Anish", pairingStatus: .solo); p.iAmPartnerA = true
            ctx.insert(p); try ctx.save()
        }
        #expect(inviter.myDisplayNameForPairing == "Anish")

        let (acceptor, _) = try makeCoordinatorWithSeed { ctx in
            let p = Partnership(pairingStatus: .solo); p.iAmPartnerA = false; p.partnerBDisplayName = "Teenu"
            ctx.insert(p); try ctx.save()
        }
        #expect(acceptor.myDisplayNameForPairing == "Teenu")
    }

    @Test func myDisplayNameForPairing_emptyWhenNoPartnership() throws {
        let (c, _) = try makeCoordinatorWithSeed { _ in }
        #expect(c.myDisplayNameForPairing == "")
    }

    // MARK: - C3 3× backoff

    @Test func beginInvite_retriesZoneBusyUpTo3TimesThenSucceeds() async throws {
        let gw = InMemoryCloudKitGateway()
        await gw.enqueueEnsureZoneError(.wrapped(code: .zoneBusy, description: "b"))
        await gw.enqueueEnsureZoneError(.wrapped(code: .zoneBusy, description: "b"))
        let (c, _) = try makeCoordinator(gw: gw)
        await c.beginPairing()
        await c.beginInvite()
        if case .inviting = c.phase { } else { Issue.record("expected .inviting, got \(c.phase)") }
    }

    @Test func beginInvite_failsAfter3RetriesExhaust() async throws {
        let gw = InMemoryCloudKitGateway()
        for _ in 0..<4 { await gw.enqueueEnsureZoneError(.wrapped(code: .zoneBusy, description: "b")) }
        let (c, _) = try makeCoordinator(gw: gw)
        await c.beginPairing()
        await c.beginInvite()
        if case .error(let e) = c.phase, e == .zoneBusy { } else {
            Issue.record("expected .zoneBusy error, got \(c.phase)")
        }
    }

    // MARK: - C5 shareTokenStale auto-regen

    @Test func beginInvite_shareTokenStale_autoRegeneratesOnce() async throws {
        let gw = InMemoryCloudKitGateway()
        await gw.enqueueCreateShareError(.wrapped(code: .alreadyShared, description: "stale"))
        let (c, _) = try makeCoordinator(gw: gw)
        await c.beginPairing()
        await c.beginInvite()
        if case .inviting = c.phase { } else { Issue.record("expected .inviting") }
        let createCalls = await gw.calls.filter { $0.name == "createShare" }.count
        #expect(createCalls == 2)
    }

    // MARK: - C6 scan / code-entry transitions

    @Test func beginScan_transitionsToScanningOnly_fromChoosingRole() async throws {
        let (c, _) = try makeCoordinator()
        await c.beginPairing()
        await c.beginScan()
        #expect(c.phase == .scanning)
    }

    @Test func beginCodeEntry_transitionsFromChoosingRole() async throws {
        let (c, _) = try makeCoordinator()
        await c.beginPairing()
        await c.beginCodeEntry()
        #expect(c.phase == .enteringCode)
    }

    @Test func beginCodeEntry_fromScanning_routesToCodeEntry() async throws {
        let (c, _) = try makeCoordinator()
        await c.beginPairing()
        await c.beginScan()
        await c.beginCodeEntry()
        #expect(c.phase == .enteringCode)
    }

    // MARK: - C7 submitCode

    @Test func submitCode_resolvesAndAcceptsAndTransitionsToExchangingNames() async throws {
        let (c, gw) = try makeCoordinator()
        let url = URL(string: "https://www.icloud.com/share/abc")!
        await gw.preSeedManualCode(ManualCodeEntry(
            code: "ABC23K567", shareURL: url,
            createdAt: Date(), expiresAt: Date().addingTimeInterval(600)
        ))
        await c.beginPairing()
        await c.beginCodeEntry()
        await c.submitCode("abc-23k-567")           // normalized to ABC23K567
        if case .exchangingNames = c.phase { } else {
            Issue.record("expected .exchangingNames, got \(c.phase)")
        }
    }

    @Test func submitCode_notFound_surfacesError() async throws {
        let (c, _) = try makeCoordinator()
        await c.beginPairing()
        await c.beginCodeEntry()
        await c.submitCode("ZZZZZZZZZ")
        if case .error(let e) = c.phase, e == .manualCodeNotFound { } else {
            Issue.record("expected .manualCodeNotFound, got \(c.phase)")
        }
    }

    @Test func submitCode_expired_surfacesExpiredError() async throws {
        let (c, gw) = try makeCoordinator()
        await gw.preSeedManualCode(ManualCodeEntry(
            code: "EXPIRED99",
            shareURL: URL(string: "https://x")!,
            createdAt: Date().addingTimeInterval(-3600),
            expiresAt: Date().addingTimeInterval(-60)
        ))
        await c.beginPairing()
        await c.beginCodeEntry()
        await c.submitCode("EXPIRED99")
        if case .error(let e) = c.phase, e == .manualCodeExpired { } else {
            Issue.record("expected .manualCodeExpired")
        }
    }

    // MARK: - C8 accept 3× retry

    @Test func acceptShare_retriesOnZoneBusy_upTo3x_thenSucceeds() async throws {
        let (c, gw) = try makeCoordinator()
        await gw.preSeedManualCode(ManualCodeEntry(
            code: "OK23K5678", shareURL: URL(string: "https://x")!,
            createdAt: Date(), expiresAt: Date().addingTimeInterval(600)
        ))
        await gw.enqueueAcceptShareError(.wrapped(code: .zoneBusy, description: "b"))
        await gw.enqueueAcceptShareError(.wrapped(code: .zoneBusy, description: "b"))
        await c.beginPairing()
        await c.beginCodeEntry()
        await c.submitCode("OK23K5678")
        if case .exchangingNames = c.phase { } else {
            Issue.record("expected .exchangingNames, got \(c.phase)")
        }
    }

    @Test func acceptShare_failsAfter3Retries_surfacesError() async throws {
        let (c, gw) = try makeCoordinator()
        await gw.preSeedManualCode(ManualCodeEntry(
            code: "FAIL23456", shareURL: URL(string: "https://x")!,
            createdAt: Date(), expiresAt: Date().addingTimeInterval(600)
        ))
        for _ in 0..<4 { await gw.enqueueAcceptShareError(.wrapped(code: .zoneBusy, description: "b")) }
        await c.beginPairing()
        await c.beginCodeEntry()
        await c.submitCode("FAIL23456")
        if case .error(let e) = c.phase, e == .zoneBusy { } else {
            Issue.record("expected .zoneBusy, got \(c.phase)")
        }
    }

    // MARK: - C9 universal-link accept
    // CKShare.Metadata cannot be constructed in unit tests (init is unavailable in Swift).
    // This flow is verified on-device via AppDelegate's `userDidAcceptCloudKitShareWith` callback.

    // MARK: - C10 already-paired guard

    @Test func acceptShare_whenLocalPartnershipIsActive_surfacesGuard() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let existing = Partnership(partnerBDisplayName: "Priya", pairingStatus: .active)
        ctx.insert(existing); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await gw.preSeedManualCode(ManualCodeEntry(
            code: "NEW23K567", shareURL: URL(string: "https://x")!,
            createdAt: Date(), expiresAt: Date().addingTimeInterval(600)
        ))
        await c.beginPairing()
        await c.beginCodeEntry()
        await c.submitCode("NEW23K567")
        if case .error(.alreadyPairedElsewhere(let name)) = c.phase {
            #expect(name == "Priya")
        } else {
            Issue.record("expected .alreadyPairedElsewhere, got \(c.phase)")
        }
    }

    // MARK: - C11 finalize

    @Test func finalizePair_writesAcceptorName_andTransitionsToActive() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        // Acceptor's onboarding-saved name lives on the solo Partnership before pair.
        let pre = Partnership(partnerADisplayName: "Priya", pairingStatus: .solo)
        ctx.insert(pre); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        await gw.preSeedSharedPartnership(SharedPartnershipSnapshot(
            partnerADisplayName: "Anish",
            partnerBDisplayName: nil,
            createdAt: Date()
        ))
        await gw.preSeedManualCode(ManualCodeEntry(
            code: "AK23K5679", shareURL: URL(string: "https://x")!,
            createdAt: Date(), expiresAt: Date().addingTimeInterval(600)
        ))
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.beginPairing()
        await c.beginCodeEntry()
        await c.submitCode("AK23K5679")
        await c.finalizeAsAcceptor()                        // <-- no parameter
        if case .paired(let p) = c.phase {
            #expect(p.pairingStatus == .active)
            #expect(p.partnerBDisplayName == "Priya")        // captured from solo partnership
            #expect(p.partnerADisplayName == "Anish")         // pulled from snapshot (inviter)
        } else {
            Issue.record("expected .paired, got \(c.phase)")
        }
    }

    @Test func finalizeAsInviter_clearsPendingLedger_soPostPairCancelDoesNotDeleteShare() async throws {
        // Regression: runInvite populated invites.pending; without clearing it in
        // finalizeAsInviter, cancel()-on-sheet-dismiss would delete the live share.
        let (c, gw) = try makeCoordinator()
        await c.beginPairing()
        await c.beginInvite()
        guard case .inviting = c.phase else { Issue.record("expected .inviting"); return }
        let shareCountBefore = await gw.calls.filter { $0.name == "createShare" }.count
        #expect(shareCountBefore == 1)

        await c.finalizeAsInviter()
        // Simulate sheet dismiss: cancel() should now be a no-op for the share.
        await c.cancel()

        let deleteCalls = await gw.calls.filter { $0.name == "deleteShare" }
        #expect(deleteCalls.isEmpty, "deleteShare must not run after successful pairing")
    }

    // MARK: - C12 unpair

    @Test func finalizeAsInviter_recoveryPath_finalizesWhenIdleWithPendingPartnership() async throws {
        // C-1 recovery: app was backgrounded during QR wait, phase reset to .idle by
        // cancel()-on-dismiss, but pairingStatus stayed .pending. Push on relaunch must
        // finalize silently without requiring .inviting phase.
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let p = Partnership(partnerADisplayName: "Ani", pairingStatus: .pending)
        ctx.insert(p); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        await gw.preSeedSharedPartnership(SharedPartnershipSnapshot(
            partnerADisplayName: "Ani", partnerBDisplayName: nil, createdAt: Date()
        ))
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        // Phase is .idle (post-cancel), partnership is .pending
        #expect(c.phase == .idle)
        #expect(p.pairingStatus == .pending)
        await c.finalizeAsInviter()
        #expect(p.pairingStatus == .active)
        #expect(c.phase == .idle, "recovery leaves phase .idle so RootView picks up the change")
    }

    @Test func unpair_transitionsToUnpaired_andDeletesShareAndRootRecord() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let p = Partnership(
            partnerADisplayName: "Anish", partnerBDisplayName: "Priya",
            pairingStatus: .active
        )
        ctx.insert(p); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.unpair()
        #expect(p.pairingStatus == .unpaired)
        #expect(p.unpairedAt != nil)
        let callNames = await gw.calls.map(\.name)
        #expect(callNames.contains("deleteShare"))
        #expect(callNames.contains("deleteRootRecord"), "orphaned root record must be cleaned up")
    }

    // MARK: - C13 reinvite

    @Test func reinvite_within30d_resetsToIdleForRoleChooser() async throws {
        // reinvite() must NOT auto-start the invite — it resets to idle so the role
        // chooser sheet can let the user decide whether to be inviter or acceptor.
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let p = Partnership(
            partnerADisplayName: "Anish", partnerBDisplayName: "Priya",
            pairingStatus: .unpaired
        )
        p.unpairedAt = Date().addingTimeInterval(-60 * 60 * 24)    // 1 day ago
        ctx.insert(p); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.reinvite()
        #expect(p.pairingStatus == .solo)   // reset to solo; role chooser will start the flow
        #expect(c.phase == .idle)           // PairingFlowView.task fires beginPairing() from here
    }

    @Test func reinvite_after30d_refusesAndStaysUnpaired() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let p = Partnership(pairingStatus: .unpaired)
        p.unpairedAt = Date().addingTimeInterval(-60 * 60 * 24 * 31)    // 31 days ago
        ctx.insert(p); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.reinvite()
        #expect(p.pairingStatus == .unpaired)
    }

    @Test func finalizePair_rePairingAcceptor_capturesNameFromPartnerBDisplayName() async throws {
        // Re-pair scenario: acceptor was previously the acceptor so their name is in
        // partnerBDisplayName. partnerADisplayName holds the old inviter's name.
        // finalizeAsAcceptor must show the acceptor's own name, not the old inviter's.
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let pre = Partnership(
            partnerADisplayName: "OldInviterName",
            partnerBDisplayName: "Teenu",
            pairingStatus: .unpaired,
            iAmPartnerA: false          // was acceptor in previous session
        )
        pre.unpairedAt = Date().addingTimeInterval(-60)
        ctx.insert(pre); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        await gw.preSeedSharedPartnership(SharedPartnershipSnapshot(
            partnerADisplayName: "Ani",
            partnerBDisplayName: nil,
            createdAt: Date()
        ))
        await gw.preSeedManualCode(ManualCodeEntry(
            code: "RP23K5679", shareURL: URL(string: "https://x")!,
            createdAt: Date(), expiresAt: Date().addingTimeInterval(600)
        ))
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.beginPairing()
        await c.beginCodeEntry()
        await c.submitCode("RP23K5679")
        await c.finalizeAsAcceptor()
        if case .paired(let p) = c.phase {
            #expect(p.partnerBDisplayName == "Teenu")   // own name from previous session
            #expect(p.partnerADisplayName == "Ani")      // from snapshot
        } else {
            Issue.record("expected .paired, got \(c.phase)")
        }
    }

    @Test func beginInvite_whenPreviouslyAcceptor_usesOwnNameFromPartnerBField() async throws {
        // Role-swap: user was previously the acceptor (iAmPartnerA=false), so their own
        // name is in partnerBDisplayName. beginInvite must read from there, not from
        // partnerADisplayName (which holds the OLD partner's name).
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let pre = Partnership(
            partnerADisplayName: "OldPartnerName",   // previous inviter's name (not mine)
            partnerBDisplayName: "Evaan",             // MY name (was acceptor)
            pairingStatus: .unpaired,
            iAmPartnerA: false                        // was acceptor in previous session
        )
        pre.unpairedAt = Date().addingTimeInterval(-60)
        ctx.insert(pre); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.beginPairing()
        await c.beginInvite()
        let writeCall = await gw.calls.first(where: { $0.name == "writeMyDisplayName" })
        #expect(writeCall?.arg == "Evaan", "invite must use own name from partnerBDisplayName, not old partner's name")
    }

    @Test func beginInvite_clearsStalePartnerBDisplayName() async throws {
        // When the inviter starts a fresh invite, any leftover partnerBDisplayName from a
        // previous session (e.g., when they were previously the acceptor) must be cleared
        // so it doesn't bleed through to the paired view as the "partner" name.
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let pre = Partnership(
            partnerADisplayName: "Anish",
            partnerBDisplayName: "Anish",   // stale: was own name when previously acceptor
            pairingStatus: .solo
        )
        ctx.insert(pre); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.beginPairing()
        await c.beginInvite()
        let fetched = try ctx.fetch(FetchDescriptor<Partnership>()).first!
        #expect(fetched.partnerBDisplayName == nil)
    }

    @Test func refreshSharedSnapshot_nilForActivePartnership_setsUnpaired() async throws {
        // When refreshSharedSnapshot returns nil for an active partnership, infer that the
        // partner deleted the share (remote unpair). Mark local status as .unpaired.
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let p = Partnership(
            partnerADisplayName: "Anish", partnerBDisplayName: "Priya",
            pairingStatus: .active
        )
        ctx.insert(p); try ctx.save()
        let gw = InMemoryCloudKitGateway()   // no pre-seeded snapshot → returns nil
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.refreshSharedSnapshot()
        #expect(p.pairingStatus == .unpaired)
        #expect(p.unpairedAt != nil)
    }

    @Test func zoneChangeNotification_nilPublicKey_doesNotOverwriteExistingKey() async throws {
        // I-3: handleZoneChangeNotification must not overwrite a previously-synced key
        // when the snapshot has a nil value for that field (e.g., schema gap in Production).
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let existingKey = Data(repeating: 0xAB, count: 32)
        let p = Partnership(pairingStatus: .active, iAmPartnerA: true)
        p.partnerPublicKey = existingKey
        ctx.insert(p); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        // Snapshot with nil B-side key (Production schema gap)
        await gw.setSnapshot(SharedPartnershipSnapshot(
            partnerADisplayName: "Alice", partnerBDisplayName: "Bob",
            createdAt: Date(),
            partnerBPublicKey: nil
        ))
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.handleZoneChangeNotification()
        let updated = try ctx.fetch(FetchDescriptor<Partnership>()).first!
        #expect(updated.partnerPublicKey == existingKey, "nil snapshot key must not overwrite existing key")
    }

    // MARK: - C15 updateMyDisplayName

    @Test func updateMyDisplayName_returnsOkOnSuccess_andUpdatesLocal() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let p = Partnership(
            partnerADisplayName: "Anish", partnerBDisplayName: "Priya",
            pairingStatus: .active
        )
        ctx.insert(p); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        await gw.preSeedSharedPartnership(SharedPartnershipSnapshot(
            partnerADisplayName: "Anish", partnerBDisplayName: "Priya", createdAt: Date()
        ))
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        let result = await c.updateMyDisplayName("Ani", asPartnerA: true)
        if case .ok = result { } else { Issue.record("expected .ok, got \(result)") }
        let snap = try await gw.fetchSharedPartnershipSnapshot()
        #expect(snap?.partnerADisplayName == "Ani")
        #expect(p.partnerADisplayName == "Ani")
    }

    @Test func updateMyDisplayName_networkError_returnsOffline_butLocalStillUpdates() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let p = Partnership(partnerADisplayName: "Anish", pairingStatus: .active)
        ctx.insert(p); try ctx.save()
        let gw = ThrowingWriteNameGateway()       // throws .networkUnavailable
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        let result = await c.updateMyDisplayName("Ani", asPartnerA: true)
        if case .offline = result { } else { Issue.record("expected .offline, got \(result)") }
        #expect(p.partnerADisplayName == "Ani")    // local still updated
    }

    @Test func updateMyDisplayName_shareNotFound_returnsShareNotFound_butLocalStillUpdates() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let p = Partnership(partnerADisplayName: "Anish", pairingStatus: .active)
        ctx.insert(p); try ctx.save()
        let gw = ShareNotFoundGateway()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        let result = await c.updateMyDisplayName("Ani", asPartnerA: true)
        if case .shareNotFound = result { } else { Issue.record("expected .shareNotFound, got \(result)") }
        #expect(p.partnerADisplayName == "Ani")    // local still updated
    }

    @Test func updateMyDisplayName_otherCKError_returnsCloudFailed_butLocalStillUpdates() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let p = Partnership(partnerADisplayName: "Anish", pairingStatus: .active)
        ctx.insert(p); try ctx.save()
        let gw = InvalidArgumentsGateway()         // throws .invalidArguments (e.g. schema mismatch)
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        let result = await c.updateMyDisplayName("Ani", asPartnerA: true)
        if case .cloudFailed = result { } else { Issue.record("expected .cloudFailed, got \(result)") }
        #expect(p.partnerADisplayName == "Ani")    // local still updated
    }

    // MARK: - C16 cancel revokes

    @Test func cancelFromInviting_revokesShareAndDeletesCode() async throws {
        let (c, gw) = try makeCoordinator()
        await c.beginPairing()
        await c.beginInvite()
        let before = await gw.manualCodes.count
        #expect(before == 1)
        await c.cancel()
        #expect(c.phase == .idle)
        let after = await gw.manualCodes.count
        #expect(after == 0)
        let callNames = await gw.calls.map(\.name)
        #expect(callNames.contains("deleteShare"))
    }

    // MARK: - C17 retry

    @Test func retry_fromInviteError_reenters_choosingRole() async throws {
        let gw = InMemoryCloudKitGateway()
        for _ in 0..<4 { await gw.enqueueEnsureZoneError(.wrapped(code: .zoneBusy, description: "b")) }
        let (c, _) = try makeCoordinator(gw: gw)
        await c.beginPairing()
        await c.beginInvite()
        if case .error = c.phase { } else { Issue.record("expected error, got \(c.phase)") }
        await c.retry()
        #expect(c.phase == .choosingRole)
    }

    // MARK: - C18 keypair gen

    @Test func beginInviteGeneratesAndPersistsKeypair() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let gw = InMemoryCloudKitGateway()
        let keychain = InMemoryKeychain()
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: keychain)
        await c.beginPairing()
        await c.beginInvite()
        let priv = try keychain.privateKey()
        let partnership = try ctx.fetch(FetchDescriptor<Partnership>()).first!
        #expect(partnership.myPublicKey == priv.publicKey.rawRepresentation)
        #expect(partnership.myPublicKey.count == 32)
    }

    // MARK: - C19 handleZoneChangeNotification

    @Test func zoneChangePopulatesPartnerPublicKey() async throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let ctx = container.mainContext
        let p = Partnership(pairingStatus: .active, iAmPartnerA: true)
        ctx.insert(p); try ctx.save()
        let gw = InMemoryCloudKitGateway()
        let partnerPub = MessageCrypto.generateKeypair().publicKey
        await gw.setSnapshot(SharedPartnershipSnapshot(
            partnerADisplayName: "Alice", partnerBDisplayName: "Bob",
            createdAt: Date(),
            partnerAPublicKey: nil,
            partnerBPublicKey: partnerPub.rawRepresentation
        ))
        let c = PairingCoordinator(gateway: gw, modelContext: ctx, sleeper: NoSleepSleeper(), keychain: InMemoryKeychain(), hasUbiquityToken: { true })
        await c.handleZoneChangeNotification()
        let updated = try ctx.fetch(FetchDescriptor<Partnership>()).first!
        #expect(updated.partnerPublicKey == partnerPub.rawRepresentation)
    }
}

/// Test-only gateway that throws on writeMyDisplayName for the cloud-failure path.
/// Other methods delegate to the in-memory implementation.
private actor ThrowingWriteNameGateway: CloudKitGateway {
    private let inner = InMemoryCloudKitGateway()
    func accountStatus() async throws -> CKAccountStatus { try await inner.accountStatus() }
    func ensureSharedZone() async throws -> CKRecordZone.ID { try await inner.ensureSharedZone() }
    func createShare(rootRecordID: CKRecord.ID) async throws -> (share: CKShare, shareURL: URL) {
        try await inner.createShare(rootRecordID: rootRecordID)
    }
    func acceptShare(metadata: CKShare.Metadata) async throws -> CKShare {
        try await inner.acceptShare(metadata: metadata)
    }
    func acceptShareByURL(_ shareURL: URL) async throws -> CKShare {
        try await inner.acceptShareByURL(shareURL)
    }
    func fetchExistingShare(rootRecordID: CKRecord.ID) async throws -> CKShare? {
        try await inner.fetchExistingShare(rootRecordID: rootRecordID)
    }
    func deleteShare(rootRecordID: CKRecord.ID) async throws {
        try await inner.deleteShare(rootRecordID: rootRecordID)
    }
    func deleteRootRecord(rootRecordID: CKRecord.ID) async throws {
        try await inner.deleteRootRecord(rootRecordID: rootRecordID)
    }
    func publishManualCode(_ entry: ManualCodeEntry) async throws { try await inner.publishManualCode(entry) }
    func resolveManualCode(_ code: String) async throws -> URL { try await inner.resolveManualCode(code) }
    func deleteManualCode(_ code: String) async throws { try await inner.deleteManualCode(code) }
    func subscribeToZoneChanges(zoneID: CKRecordZone.ID) async throws { try await inner.subscribeToZoneChanges(zoneID: zoneID) }
    func fetchSharedPartnershipSnapshot() async throws -> SharedPartnershipSnapshot? {
        try await inner.fetchSharedPartnershipSnapshot()
    }
    func fetchSharedPartnershipSnapshotAsAcceptor() async throws -> SharedPartnershipSnapshot? {
        try await inner.fetchSharedPartnershipSnapshotAsAcceptor()
    }
    func writeMyDisplayName(_ name: String, asPartnerA: Bool) async throws {
        throw GatewayError.wrapped(code: .networkUnavailable, description: "test")
    }
    func writeMyPublicKey(_ key: Data, asPartnerA: Bool) async throws {
        try await inner.writeMyPublicKey(key, asPartnerA: asPartnerA)
    }
    func acceptorHandshakeKey(for shareURL: URL) -> String { "ah-\(shareURL.lastPathComponent.prefix(40))" }
    func publishAcceptorHandshake(key: String, name: String, publicKey: Data) async throws { try await inner.publishAcceptorHandshake(key: key, name: name, publicKey: publicKey) }
    func fetchAcceptorHandshake(key: String) async throws -> (name: String?, publicKey: Data?)? { try await inner.fetchAcceptorHandshake(key: key) }
    func deleteAcceptorHandshake(key: String) async throws { try await inner.deleteAcceptorHandshake(key: key) }
}

/// Test-only gateway that throws `GatewayError.shareNotFound` on writeMyDisplayName.
/// Other methods delegate to the in-memory implementation.
private actor ShareNotFoundGateway: CloudKitGateway {
    private let inner = InMemoryCloudKitGateway()
    func accountStatus() async throws -> CKAccountStatus { try await inner.accountStatus() }
    func ensureSharedZone() async throws -> CKRecordZone.ID { try await inner.ensureSharedZone() }
    func createShare(rootRecordID: CKRecord.ID) async throws -> (share: CKShare, shareURL: URL) {
        try await inner.createShare(rootRecordID: rootRecordID)
    }
    func acceptShare(metadata: CKShare.Metadata) async throws -> CKShare {
        try await inner.acceptShare(metadata: metadata)
    }
    func acceptShareByURL(_ shareURL: URL) async throws -> CKShare {
        try await inner.acceptShareByURL(shareURL)
    }
    func fetchExistingShare(rootRecordID: CKRecord.ID) async throws -> CKShare? {
        try await inner.fetchExistingShare(rootRecordID: rootRecordID)
    }
    func deleteShare(rootRecordID: CKRecord.ID) async throws { try await inner.deleteShare(rootRecordID: rootRecordID) }
    func deleteRootRecord(rootRecordID: CKRecord.ID) async throws { try await inner.deleteRootRecord(rootRecordID: rootRecordID) }
    func publishManualCode(_ entry: ManualCodeEntry) async throws { try await inner.publishManualCode(entry) }
    func resolveManualCode(_ code: String) async throws -> URL { try await inner.resolveManualCode(code) }
    func deleteManualCode(_ code: String) async throws { try await inner.deleteManualCode(code) }
    func subscribeToZoneChanges(zoneID: CKRecordZone.ID) async throws { try await inner.subscribeToZoneChanges(zoneID: zoneID) }
    func fetchSharedPartnershipSnapshot() async throws -> SharedPartnershipSnapshot? {
        try await inner.fetchSharedPartnershipSnapshot()
    }
    func fetchSharedPartnershipSnapshotAsAcceptor() async throws -> SharedPartnershipSnapshot? {
        try await inner.fetchSharedPartnershipSnapshotAsAcceptor()
    }
    func writeMyDisplayName(_ name: String, asPartnerA: Bool) async throws {
        throw GatewayError.shareNotFound
    }
    func writeMyPublicKey(_ key: Data, asPartnerA: Bool) async throws {
        try await inner.writeMyPublicKey(key, asPartnerA: asPartnerA)
    }
    func acceptorHandshakeKey(for shareURL: URL) -> String { "ah-\(shareURL.lastPathComponent.prefix(40))" }
    func publishAcceptorHandshake(key: String, name: String, publicKey: Data) async throws { try await inner.publishAcceptorHandshake(key: key, name: name, publicKey: publicKey) }
    func fetchAcceptorHandshake(key: String) async throws -> (name: String?, publicKey: Data?)? { try await inner.fetchAcceptorHandshake(key: key) }
    func deleteAcceptorHandshake(key: String) async throws { try await inner.deleteAcceptorHandshake(key: key) }
}

/// Test-only gateway that throws `.invalidArguments` (CK 12) — the schema-mismatch
/// case that should map to `.cloudFailed` (not `.offline` or `.shareNotFound`).
private actor InvalidArgumentsGateway: CloudKitGateway {
    private let inner = InMemoryCloudKitGateway()
    func accountStatus() async throws -> CKAccountStatus { try await inner.accountStatus() }
    func ensureSharedZone() async throws -> CKRecordZone.ID { try await inner.ensureSharedZone() }
    func createShare(rootRecordID: CKRecord.ID) async throws -> (share: CKShare, shareURL: URL) {
        try await inner.createShare(rootRecordID: rootRecordID)
    }
    func acceptShare(metadata: CKShare.Metadata) async throws -> CKShare {
        try await inner.acceptShare(metadata: metadata)
    }
    func acceptShareByURL(_ shareURL: URL) async throws -> CKShare {
        try await inner.acceptShareByURL(shareURL)
    }
    func fetchExistingShare(rootRecordID: CKRecord.ID) async throws -> CKShare? {
        try await inner.fetchExistingShare(rootRecordID: rootRecordID)
    }
    func deleteShare(rootRecordID: CKRecord.ID) async throws { try await inner.deleteShare(rootRecordID: rootRecordID) }
    func deleteRootRecord(rootRecordID: CKRecord.ID) async throws { try await inner.deleteRootRecord(rootRecordID: rootRecordID) }
    func publishManualCode(_ entry: ManualCodeEntry) async throws { try await inner.publishManualCode(entry) }
    func resolveManualCode(_ code: String) async throws -> URL { try await inner.resolveManualCode(code) }
    func deleteManualCode(_ code: String) async throws { try await inner.deleteManualCode(code) }
    func subscribeToZoneChanges(zoneID: CKRecordZone.ID) async throws { try await inner.subscribeToZoneChanges(zoneID: zoneID) }
    func fetchSharedPartnershipSnapshot() async throws -> SharedPartnershipSnapshot? {
        try await inner.fetchSharedPartnershipSnapshot()
    }
    func fetchSharedPartnershipSnapshotAsAcceptor() async throws -> SharedPartnershipSnapshot? {
        try await inner.fetchSharedPartnershipSnapshotAsAcceptor()
    }
    func writeMyDisplayName(_ name: String, asPartnerA: Bool) async throws {
        throw GatewayError.wrapped(code: .invalidArguments, description: "schema mismatch")
    }
    func writeMyPublicKey(_ key: Data, asPartnerA: Bool) async throws {
        try await inner.writeMyPublicKey(key, asPartnerA: asPartnerA)
    }
    func acceptorHandshakeKey(for shareURL: URL) -> String { "ah-\(shareURL.lastPathComponent.prefix(40))" }
    func publishAcceptorHandshake(key: String, name: String, publicKey: Data) async throws { try await inner.publishAcceptorHandshake(key: key, name: name, publicKey: publicKey) }
    func fetchAcceptorHandshake(key: String) async throws -> (name: String?, publicKey: Data?)? { try await inner.fetchAcceptorHandshake(key: key) }
    func deleteAcceptorHandshake(key: String) async throws { try await inner.deleteAcceptorHandshake(key: key) }
}
