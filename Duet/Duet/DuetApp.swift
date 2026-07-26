import CloudKit
import CryptoKit
import SwiftData
import SwiftUI
import UIKit

@main
struct DuetApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var appState = AppState()
    private let container: ModelContainer
    @State private var coordinator: PairingCoordinator
    @State private var messagingCoordinator: MessagingCoordinator?
    @State private var rulesCoordinator: RulesCoordinator?
    @State private var choresCoordinator: ChoresCoordinator?
    @State private var calendarCoordinator: CalendarCoordinator?
    @State private var shoppingCoordinator: ShoppingCoordinator?
    @State private var expensesCoordinator: ExpensesCoordinator?
    @State private var journalCoordinator: JournalCoordinator?
    @State private var frictionCoordinator: FrictionCoordinator?
    @State private var rewardsCoordinator: RewardsCoordinator?
    @State private var cycleCoordinator: CycleCoordinator?
    @State private var stepCoordinator: StepCoordinator?
    @State private var updateService = AppUpdateService()
    /// True while the secondary coordinators were built with Solo (local-only) gateways.
    @State private var coordinatorsBuiltSolo = false

    init() {
        // Under XCTest/Swift Testing the app host must not register any @Model types.
        // SwiftData corrupts its internal NSManagedObjectModel when two ModelContainers
        // in the same process register the same type — any subsequent insert/fetch hits
        // a brk #1 trap. Each test creates its own isolated container; the host stub
        // needs zero models (tests never call the app-level coordinators).
        let isUnderTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let ctr: ModelContainer
        if isUnderTest {
            do {
                let cfg = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
                ctr = try ModelContainer(for: Schema([]), configurations: [cfg])
            } catch {
                fatalError("Empty-schema stub ModelContainer failed under test: \(error)")
            }
        } else {
            do { ctr = try DataStack.makeContainer() }
            catch {
                let ns = error as NSError
                print("‼️ ModelContainer+CloudKit failed: \(error)")
                print("‼️ NSError domain=\(ns.domain) code=\(ns.code) userInfo=\(ns.userInfo)")
                // Retry WITH CloudKit after wipe so Partnership re-syncs from iCloud.
                // Old code fell back to no-CloudKit — Partnership never returned.
                DataStack.destroyLocalStore()
                do { ctr = try DataStack.makeContainer() }
                catch {
                    do { ctr = try DataStack.makeContainer(cloudKit: false) }
                    catch { fatalError("ModelContainer failed even without CloudKit: \(error)") }
                }
            }
            // Deduplicate Partnership rows — NSPersistentCloudKitContainer + PartnershipSnapshot
            // can create multiple rows. buildMessagingCoordinator needs exactly ONE active row;
            // with multiple rows the first-pass filter never finds it and the coordinator is never built.
            PartnershipSnapshot.deduplicateAndRehydrate(context: ctr.mainContext)
        }
        self.container = ctr
        _coordinator = State(wrappedValue: PairingCoordinator(
            gateway: LiveCloudKitGateway(),
            modelContext: ctr.mainContext
        ))
        if !isUnderTest {
            // App was updated → wipe all sync checkpoints so every feature's next fetch
            // is a full cloud re-download (heals any locally-lost records). Must run
            // BEFORE any coordinator is built.
            VersionHeal.runIfNeeded()
            AppAppearance.configure()
            PairingSweeper.register(container: ctr, gateway: LiveCloudKitGateway())
            PairingSweeper.scheduleNext()
            RulesSweeper.register(container: ctr, gateway: LiveRulesGateway(
                container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
                zoneID: CKRecordZone.ID(zoneName: "Duet", ownerName: CKCurrentUserDefaultName),
                iAmInviter: true
            ))
            RulesSweeper.scheduleNext()
            ChoreSweeper.registerScheduler(container: ctr)
            ChoreSweeper.registerCleanup(container: ctr)
            ChoreSweeper.scheduleNextScheduler()
            ChoreSweeper.scheduleNextCleanup()
            ExpenseSweeper.register(container: ctr)
            ExpenseSweeper.scheduleNext()
            CalendarSweeper.register(container: ctr)
            CalendarSweeper.scheduleNext()
            Task { await CalendarNotificationService.sweepOnLaunch(context: ctr.mainContext) }
            // I6 — removed early synchronous build with empty myUserRecordName.
            // The async .task calls refreshMessagingCoordinatorIfNeeded() which builds
            // with the real user record name. The brief nil window is fine — views
            // already guard for a nil coordinator.
        }
    }

    var body: some Scene {
        WindowGroup {
            contentView
                .environment(appState)
                .environment(coordinator)
                .environment(updateService)
                .modelContainer(container)
                .preferredColorScheme(appState.appearanceMode.colorScheme)
                // Check the App Store for a newer version (automatic, offline-safe,
                // no-op pre-launch). Concurrent with coordinator build — independent.
                .task { await updateService.refresh() }
                .task {
                    // Register for remote notifications on EVERY launch, for BOTH partners.
                    // Previously this only fired during the inviter's `.inviting` phase, so the
                    // acceptor never got an APNs token and CloudKit could never push to them —
                    // messages only arrived via the foreground thread poll. Idempotent + required
                    // for CloudKit subscription pushes (silent + alert) to be delivered.
                    PushSubscriber.registerIfNeeded()
                    AppDelegate.shared?.onShareAccepted = { metadata in
                        Task { @MainActor in await coordinator.handleAcceptedShareMetadata(metadata) }
                    }
                    AppDelegate.shared?.onRemoteNotification = {
                        Task { @MainActor in
                            await coordinator.finalizeAsInviter()
                            if let mc = messagingCoordinator { await mc.handleIncomingZoneChange() }
                            await rulesCoordinator?.handleIncomingZoneChange()
                            await choresCoordinator?.handleIncomingZoneChange()
                            await calendarCoordinator?.handleIncomingZoneChange()
                            await shoppingCoordinator?.handleIncomingZoneChange()
                            await expensesCoordinator?.handleIncomingZoneChange()
                            await journalCoordinator?.handleIncomingZoneChange()
                            await frictionCoordinator?.handleIncomingZoneChange()
                            await rewardsCoordinator?.handleIncomingZoneChange()
                            await cycleCoordinator?.handleIncomingZoneChange()
                            await stepCoordinator?.handleIncomingZoneChange()
                            // If coordinator is still nil (e.g. partner key just arrived via
                            // zone-change push), try building it now.
                            if messagingCoordinator == nil {
                                await refreshMessagingCoordinatorIfNeeded()
                            }
                        }
                    }
                    // DEBUG-ONLY: each creates+deletes a throwaway private-DB zone; on a fresh
                    // install all firing at once threw a ZoneDeleted reset storm that throttled
                    // CloudKit and starved the pairing fetch (coordinators → nil). The .automatic
                    // container already auto-registers CD_ types, so these are redundant in
                    // shipping builds. See issues.md → 2026-06-07 schema-init zone storm.
                    #if DEBUG
                    await registerMessagingTypesInDevSchema()
                    await registerRulesTypesInDevSchema()
                    await registerLocationTypeInDevSchema()
                    await registerMessagePingTypeInDevSchema()
                    await registerChoreTypesInDevSchema()
                    await registerCalendarAndExpenseTypesInDevSchema()
                    await registerShoppingTypesInDevSchema()
                    await registerJournalTypesInDevSchema()
                    await registerFrictionTypesInDevSchema()
                    await registerRewardsTypesInDevSchema()
                    await registerCycleTypesInDevSchema()
                    await registerStepTypesInDevSchema()
                    #endif
                    await ExpenseSetupService.runMigrationIfNeeded(context: container.mainContext)
                    // Resolve user record name asynchronously and (re)build the coordinator
                    // if the partnership is now active.
                    await refreshMessagingCoordinatorIfNeeded()
                    // If coordinator is still nil (partner key not yet synced), refresh
                    // the CloudKit snapshot first (to populate partnerPublicKey locally)
                    // then retry building. Repeat up to 18 times (90s) with 5s gaps —
                    // extended from 6 because CloudKit zone propagation can take > 30s.
                    if messagingCoordinator == nil {
                        for _ in 0..<18 {
                            try? await Task.sleep(for: .seconds(5))
                            if messagingCoordinator != nil { break }
                            await coordinator.refreshSharedSnapshot()
                            await refreshMessagingCoordinatorIfNeeded()
                        }
                    }
                }
                .onChange(of: scenePhase) { _, new in
                    if new == .active {
                        Task { @MainActor in
                            await updateService.refresh()
                            let scheduler = ChoreScheduler(context: container.mainContext)
                            try? scheduler.run()
                            await choresCoordinator?.handleIncomingZoneChange()
                            await calendarCoordinator?.handleIncomingZoneChange()
                            await shoppingCoordinator?.handleIncomingZoneChange()
                            await expensesCoordinator?.handleIncomingZoneChange()
                            await journalCoordinator?.handleIncomingZoneChange()
                            await frictionCoordinator?.handleIncomingZoneChange()
                            await rewardsCoordinator?.handleIncomingZoneChange()
                            await cycleCoordinator?.handleIncomingZoneChange()
                            await stepCoordinator?.handleIncomingZoneChange()
                            await stepCoordinator?.fetchTodaySteps()
                            if let p = appState.partnership {
                                let partnerName = (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
                                let nudgeService = ChoreNudgeService(context: container.mainContext)
                                try? nudgeService.consumePendingNudges(iAmPartnerA: p.iAmPartnerA)
                                try? nudgeService.consumeCompletionEvents(iAmPartnerA: p.iAmPartnerA, partnerName: partnerName)
                            }
                        }
                    }
                }
                .onChange(of: coordinator.phase) { _, new in
                    if case .inviting = new {
                        PushSubscriber.registerIfNeeded()
                        // Failure 3 workaround: CKQuerySubscription not yet wired, so the
                        // inviter never receives a push when the acceptor joins. Poll every
                        // 5s (up to 3 min) so the QR screen auto-advances without a push.
                        Task { await pollForInviterFinalization() }
                    }
                    if messagingCoordinator == nil {
                        Task { await refreshMessagingCoordinatorIfNeeded() }
                    } else if case .paired = new {
                        // A new pair just completed — always reset and rebuild, even if a
                        // coordinator already exists. This ensures:
                        // 1. Fresh ECDH keys (old coordinator holds keys from prior pair).
                        // 2. ensureSubscription() fires: CloudKit auto-deletes zone subscriptions
                        //    when the shared zone is removed on unpair. Without this reset,
                        //    wasNil=false → ensureSubscription skipped → acceptor never receives
                        //    push notifications after re-pair.
                        messagingCoordinator = nil
                        rulesCoordinator = nil
                        choresCoordinator = nil
                        calendarCoordinator = nil
                        shoppingCoordinator = nil
                        expensesCoordinator = nil
                        journalCoordinator = nil
                        frictionCoordinator = nil
                        rewardsCoordinator = nil
                        cycleCoordinator = nil
                        stepCoordinator = nil
                        Task { await refreshMessagingCoordinatorIfNeeded() }
                    }
                }
        }
    }

    @ViewBuilder
    private var contentView: some View {
        if let mc = messagingCoordinator {
            RootView()
                .environment(mc)
                .environment(rulesCoordinator)
                .environment(choresCoordinator)
                .environment(calendarCoordinator)
                .environment(shoppingCoordinator)
                .environment(expensesCoordinator)
                .environment(journalCoordinator)
                .environment(frictionCoordinator)
                .environment(rewardsCoordinator)
                .environment(cycleCoordinator)
                .environment(stepCoordinator)
        } else {
            RootView()
                .environment(rulesCoordinator)   // solo rules — was only injected in the paired branch
                .environment(choresCoordinator)
                .environment(calendarCoordinator)
                .environment(shoppingCoordinator)
                .environment(expensesCoordinator)
                .environment(journalCoordinator)
                .environment(frictionCoordinator)
                .environment(rewardsCoordinator)
                .environment(cycleCoordinator)
                .environment(stepCoordinator)
        }
    }

    /// Polls CloudKit every 5s (up to 3 min) while the inviter is waiting for the
    /// acceptor to join. Stops as soon as phase is no longer .inviting.
    @MainActor
    private func pollForInviterFinalization() async {
        for _ in 0..<36 {
            guard case .inviting = coordinator.phase else { return }
            try? await Task.sleep(for: .seconds(5))
            guard case .inviting = coordinator.phase else { return }
            await coordinator.finalizeAsInviter()
        }
    }

    @MainActor
    private func refreshMessagingCoordinatorIfNeeded() async {
        let isUnderTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        guard !isUnderTest else { return }
        let containerID = "iCloud.com.anishvarghese.Duet"
        let cacheKey = "duet.userRecordName"

        // Build immediately using any cached name — prevents the 🔒 window where coordinator
        // is nil while the async CKContainer.userRecordID() round-trip completes (1–3s).
        // On first-ever launch the cache is empty so we fall through to the async path below.
        let cachedName = UserDefaults.standard.string(forKey: cacheKey) ?? ""
        // Local-only pairing self-heal before build (restore key/partner). Network = Plan B.
        PairingHealthService.runLocalChecks(context: container.mainContext)
        if messagingCoordinator == nil,
           let mc = Self.buildMessagingCoordinator(modelContext: container.mainContext, myUserRecordName: cachedName) {
            // Assign messaging + rules synchronously (both build from LOCAL data, no network)
            // so the Threads/Rules tabs are usable immediately. The network warm-up
            // (subscription register + first zone fetch) runs in the background below instead
            // of blocking every other tab behind it.
            messagingCoordinator = mc
            let rc = Self.buildRulesCoordinator(modelContext: container.mainContext, messagingCoordinator: mc)
            rulesCoordinator = rc
            if let p = try? container.mainContext.fetch(FetchDescriptor<Partnership>()).first { PartnershipSnapshot.save(p) }
            // Paired → message banners have obvious value now; ask (no-op if already decided).
            NotificationPermission.requestIfNeeded()
            warmUp {
                await mc.ensureSubscription()
                try? await mc.loadStandaloneThread()
                await rc?.ensureSubscription()
                await rc?.handleIncomingZoneChange()
            }
        }
        buildSecondaryCoordinatorsIfNeeded()

        // Resolve the real iCloud user record name and update the cache.
        if let rid = try? await CKContainer(identifier: containerID).userRecordID() {
            let realName = rid.recordName
            UserDefaults.standard.set(realName, forKey: cacheKey)
            // Rebuild if nil (first launch, no cache) OR built with wrong name (empty cache on
            // first install → myUserRecordNamePublic=="", all isMine checks wrong; or Apple ID
            // change where cached name is stale). ensureSubscription + loadStandaloneThread only
            // run when the coordinator was not previously set up (wasNil).
            let wasNil = messagingCoordinator == nil
            let hasWrongName = messagingCoordinator?.myUserRecordNamePublic != realName
            if (wasNil || hasWrongName),
               let mc = Self.buildMessagingCoordinator(modelContext: container.mainContext, myUserRecordName: realName) {
                messagingCoordinator = mc
                if wasNil {
                    await mc.ensureSubscription()
                    try? await mc.loadStandaloneThread()
                }
                if wasNil {
                    rulesCoordinator = Self.buildRulesCoordinator(modelContext: container.mainContext, messagingCoordinator: mc)
                    await rulesCoordinator?.ensureSubscription()
                    await rulesCoordinator?.handleIncomingZoneChange()
                }
            }
        }
        buildSecondaryCoordinatorsIfNeeded()
    }

    /// Builds chores/calendar/shopping/expenses (no crypto) and journal/cycle/step
    /// (reuse messaging crypto session) when each is still nil. Idempotent — safe to
    /// call repeatedly from refreshMessagingCoordinatorIfNeeded.
    @MainActor
    private func buildSecondaryCoordinatorsIfNeeded() {
        let ctx = container.mainContext
        // Solo bookkeeping: remember that this install ran with solo (local-only)
        // coordinators so (a) they can be torn down and rebuilt with Live gateways
        // the moment pairing completes, and (b) SoloBackfill knows to run once.
        if let p = try? ctx.fetch(FetchDescriptor<Partnership>()).first, p.pairingStatus == .solo {
            coordinatorsBuiltSolo = true
            UserDefaults.standard.set(true, forKey: SoloCrypto.everSoloKey)
        }
        // Pairing completed mid-session: the solo coordinators are stale (local-only
        // gateways) — tear them down so the branches below rebuild them with Live
        // gateways against the now-active partnership.
        if coordinatorsBuiltSolo, messagingCoordinator != nil {
            coordinatorsBuiltSolo = false
            choresCoordinator = nil; calendarCoordinator = nil; shoppingCoordinator = nil
            expensesCoordinator = nil; journalCoordinator = nil; rewardsCoordinator = nil
            cycleCoordinator = nil; stepCoordinator = nil
            rulesCoordinator = nil; frictionCoordinator = nil
        }
        // Build + ASSIGN every coordinator synchronously — each build is local/instant (the
        // shared-zone owner is already cached in the Partnership row). This makes each tab's
        // coordinator non-nil within milliseconds, so no tab flashes a false "Pair"/"Syncing…".
        // Network warm-up (subscription register + first zone fetch) then runs concurrently in
        // the background via `warmUp`, instead of being serialized ahead of every later tab.
        if choresCoordinator == nil, let cc = Self.buildChoresCoordinator(modelContext: ctx) {
            choresCoordinator = cc
            warmUp { await cc.ensureSubscription(); await cc.handleIncomingZoneChange() }
        }
        if calendarCoordinator == nil, let cc = Self.buildCalendarCoordinator(modelContext: ctx) {
            calendarCoordinator = cc
            warmUp { await cc.ensureSubscription(); await cc.ensurePingSubscription(); await cc.handleIncomingZoneChange() }
        }
        if shoppingCoordinator == nil, let sc = Self.buildShoppingCoordinator(modelContext: ctx) {
            shoppingCoordinator = sc
            warmUp { await sc.ensureSubscription(); await sc.handleIncomingZoneChange() }
        }
        if expensesCoordinator == nil, let ec = Self.buildExpensesCoordinator(modelContext: ctx) {
            expensesCoordinator = ec
            warmUp { await ec.ensureSubscription(); await ec.handleIncomingZoneChange() }
        }
        if journalCoordinator == nil,
           let jc = Self.buildJournalCoordinator(modelContext: ctx, messagingCoordinator: messagingCoordinator) {
            journalCoordinator = jc
            warmUp { try? await jc.ensureSubscription(); await jc.handleIncomingZoneChange() }
        }
        if rulesCoordinator == nil,
           let rc = Self.buildRulesCoordinator(modelContext: ctx, messagingCoordinator: messagingCoordinator) {
            rulesCoordinator = rc
            warmUp { await rc.ensureSubscription(); await rc.handleIncomingZoneChange() }
        }
        if frictionCoordinator == nil,
           let fc = Self.buildFrictionCoordinator(modelContext: ctx, messagingCoordinator: messagingCoordinator) {
            frictionCoordinator = fc
            warmUp { try? await fc.ensureSubscription(); await fc.handleIncomingZoneChange() }
        }
        if rewardsCoordinator == nil, let rc = Self.buildRewardsCoordinator(modelContext: ctx) {
            rewardsCoordinator = rc
            try? rc.seedIfNeeded()   // local — populate the default menu immediately
            warmUp { try? await rc.ensureSubscription(); await rc.handleIncomingZoneChange() }
        }
        if cycleCoordinator == nil,
           let cyc = Self.buildCycleCoordinator(modelContext: ctx, messagingCoordinator: messagingCoordinator) {
            cycleCoordinator = cyc
            warmUp { try? await cyc.ensureSubscription(); await cyc.handleIncomingZoneChange() }
        }
        if stepCoordinator == nil,
           let sc = Self.buildStepCoordinator(modelContext: ctx, messagingCoordinator: messagingCoordinator) {
            stepCoordinator = sc
            try? sc.setupIfNeeded()  // local — create today's StepEntry immediately
            warmUp { try? await sc.ensureSubscription(); await sc.handleIncomingZoneChange() }
        }

        // One-time solo→paired backfill: this install previously ran solo and is now
        // paired with Live coordinators — re-encrypt solo journal/cycle rows with the
        // couple's key and push ALL solo-created local data to the shared zone.
        if messagingCoordinator != nil, SoloBackfill.isNeeded {
            // Must run BEFORE any warmUp fetch task gets a chance to import partner
            // rows — synchronous here, tasks only start after this function returns.
            SoloBackfill.flipSoloRolesIfNeeded(context: ctx)
            let journal = journalCoordinator, cycle = cycleCoordinator
            let chores = choresCoordinator, calendar = calendarCoordinator
            let shopping = shoppingCoordinator, expenses = expensesCoordinator
            let rewards = rewardsCoordinator, steps = stepCoordinator
            let rules = rulesCoordinator, friction = frictionCoordinator
            warmUp {
                await SoloBackfill.run(
                    journal: journal, cycle: cycle, chores: chores, calendar: calendar,
                    shopping: shopping, expenses: expenses, rewards: rewards, steps: steps,
                    rules: rules, friction: friction
                )
            }
        }
    }

    /// Fire-and-forget background warm-up that stays on the main actor (coordinators are
    /// `@MainActor`). Lets coordinator assignment complete instantly while the network
    /// round-trips happen concurrently afterwards.
    @MainActor
    private func warmUp(_ work: @escaping @MainActor () async -> Void) {
        Task { @MainActor in await work() }
    }

    /// Returns a fully-built `MessagingCoordinator` if a fully-paired Partnership
    /// (with both keys present and a private key in the Keychain) is locally available,
    /// otherwise nil.
    @MainActor
    private static func buildMessagingCoordinator(
        modelContext: ModelContext,
        myUserRecordName: String
    ) -> MessagingCoordinator? {
        let rows = (try? modelContext.fetch(FetchDescriptor<Partnership>())) ?? []
        let p = rows.first { $0.pairingStatusRaw == PairingStatus.active.rawValue && !$0.myPublicKey.isEmpty && $0.partnerPublicKey != nil }
             ?? rows.first { $0.pairingStatusRaw == PairingStatus.active.rawValue }
        PairingSelfHeal.repairMyPublicKeyIfNeeded(p, context: modelContext)
        guard
            let p,
            p.pairingStatus == .active,
            !p.myPublicKey.isEmpty,
            let partnerPubData = p.partnerPublicKey,
            let myPriv = try? KeychainStore().privateKey(),
            let partnerPub = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: partnerPubData)
        else { return nil }

        // Inviter: zone lives in their own privateDB → use CKCurrentUserDefaultName.
        // Acceptor: zone lives in the inviter's sharedDB → must use the inviter's actual
        // record name as ownerName (stored in p.partnerZoneOwnerName during finalizeAsAcceptor).
        let zoneOwner: String
        if p.iAmPartnerA || p.partnerZoneOwnerName.isEmpty {
            zoneOwner = CKCurrentUserDefaultName
        } else {
            zoneOwner = p.partnerZoneOwnerName
        }
        let zoneID = CKRecordZone.ID(zoneName: "Duet", ownerName: zoneOwner)
        let gateway = LiveMessagingGateway(
            container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
            zoneID: zoneID,
            iAmInviter: p.iAmPartnerA
        )
        let keychain = KeychainStore()
        let session = MessageCryptoSession(
            myPrivateKey: myPriv,
            partnerPublicKey: partnerPub,
            partnershipID: p.id,
            keychain: keychain
        )
        let myName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
        let pingGateway = LiveMessagePingGateway(
            container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
        )
        return MessagingCoordinator(
            partnership: p,
            myUserRecordName: myUserRecordName,
            myDisplayName: myName,
            modelContext: modelContext,
            gateway: gateway,
            cryptoSession: session,
            pingGateway: pingGateway
        )
    }

    /// Returns a fully-built `RulesCoordinator` reusing the shared `MessageCryptoSession`
    /// from the already-built `MessagingCoordinator` — zero new key material.
    @MainActor
    private static func buildRulesCoordinator(
        modelContext: ModelContext,
        messagingCoordinator mc: MessagingCoordinator?
    ) -> RulesCoordinator? {
        guard let p = try? modelContext.fetch(FetchDescriptor<Partnership>()).first else { return nil }
        // Solo: draft rules with the solo crypto session; they sync (and await partner
        // approval) after pairing via SoloBackfill re-encryption.
        if p.pairingStatus == .solo {
            guard let session = SoloCrypto.soloSession(partnershipID: p.id) else { return nil }
            let soloName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
            return RulesCoordinator(
                partnership: p,
                myUserRecordName: UserDefaults.standard.string(forKey: "duet.userRecordName") ?? "",
                myDisplayName: soloName,
                modelContext: modelContext,
                gateway: SoloRulesGateway(),
                cryptoSession: session
            )
        }
        guard let mc, p.pairingStatus == .active else { return nil }

        let zoneOwner: String
        if p.iAmPartnerA || p.partnerZoneOwnerName.isEmpty {
            zoneOwner = CKCurrentUserDefaultName
        } else {
            zoneOwner = p.partnerZoneOwnerName
        }
        let zoneID = CKRecordZone.ID(zoneName: "Duet", ownerName: zoneOwner)
        let gateway = LiveRulesGateway(
            container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
            zoneID: zoneID,
            iAmInviter: p.iAmPartnerA
        )
        let myName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
        return RulesCoordinator(
            partnership: p,
            myUserRecordName: mc.myUserRecordNamePublic,
            myDisplayName: myName,
            modelContext: modelContext,
            gateway: gateway,
            cryptoSession: mc.cryptoSessionPublic
        )
    }

    /// Returns a fully-built `ChoresCoordinator` for the active partnership.
    @MainActor
    private static func buildChoresCoordinator(modelContext: ModelContext) -> ChoresCoordinator? {
        guard let p = try? modelContext.fetch(FetchDescriptor<Partnership>()).first else { return nil }
        // Solo: local-only gateway — full feature offline; SoloBackfill pushes rows at pairing.
        if p.pairingStatus == .solo {
            return ChoresCoordinator(modelContext: modelContext, gateway: SoloChoresGateway(), iAmPartnerA: true)
        }
        guard p.pairingStatus == .active else { return nil }

        let zoneOwner: String
        if p.iAmPartnerA || p.partnerZoneOwnerName.isEmpty {
            zoneOwner = CKCurrentUserDefaultName
        } else {
            zoneOwner = p.partnerZoneOwnerName
        }
        let zoneID = CKRecordZone.ID(zoneName: "Duet", ownerName: zoneOwner)
        let gateway = LiveChoresGateway(
            container: CKContainer(identifier: "iCloud.com.anishvarghese.Duet"),
            zoneID: zoneID,
            iAmInviter: p.iAmPartnerA
        )
        return ChoresCoordinator(modelContext: modelContext, gateway: gateway, iAmPartnerA: p.iAmPartnerA)
    }

    /// Returns a fully-built `CalendarCoordinator` for the active partnership.
    @MainActor
    private static func buildCalendarCoordinator(modelContext: ModelContext) -> CalendarCoordinator? {
        guard let p = try? modelContext.fetch(FetchDescriptor<Partnership>()).first else { return nil }
        // Solo: local-only gateway — full feature offline; SoloBackfill pushes rows at pairing.
        if p.pairingStatus == .solo {
            return CalendarCoordinator(modelContext: modelContext, gateway: SoloCalendarGateway())
        }
        guard p.pairingStatus == .active else { return nil }

        let zoneOwner: String
        if p.iAmPartnerA || p.partnerZoneOwnerName.isEmpty {
            zoneOwner = CKCurrentUserDefaultName
        } else {
            zoneOwner = p.partnerZoneOwnerName
        }
        let zoneID = CKRecordZone.ID(zoneName: "Duet", ownerName: zoneOwner)
        let ck = CKContainer(identifier: "iCloud.com.anishvarghese.Duet")
        let gateway = LiveCalendarGateway(container: ck, zoneID: zoneID, iAmInviter: p.iAmPartnerA)
        // Ping slot namespace: the INVITER's real record name, derived identically on both
        // phones (matches MessagingCoordinator.pingZoneOwner at MessagingCoordinator.swift:66).
        // NOT the zone's CKCurrentUserDefaultName placeholder — partner A's own zoneID owner
        // is a local placeholder string, not partner A's actual CloudKit record name.
        let myUserRecordName = UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
        let pingZoneOwner = p.iAmPartnerA ? myUserRecordName : p.partnerZoneOwnerName
        let myName = (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? ""
        let pingGateway = LiveCalendarPingGateway(container: ck)
        return CalendarCoordinator(
            modelContext: modelContext, gateway: gateway, pingGateway: pingGateway,
            iAmPartnerA: p.iAmPartnerA, zoneOwner: pingZoneOwner, myDisplayName: myName)
    }

}

private extension CKContainer {
    func userRecordID() async throws -> CKRecord.ID {
        try await withCheckedThrowingContinuation { cont in
            self.fetchUserRecordID { recordID, error in
                if let error { cont.resume(throwing: error) }
                else if let recordID { cont.resume(returning: recordID) }
                else { cont.resume(throwing: NSError(domain: "CKContainer", code: -1)) }
            }
        }
    }
}
