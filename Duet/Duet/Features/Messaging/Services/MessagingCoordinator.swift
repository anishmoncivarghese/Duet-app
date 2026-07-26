// Duet/Duet/Features/Messaging/Services/MessagingCoordinator.swift
import CloudKit
import CryptoKit
import Foundation
import OSLog
import SwiftData

enum MessagingCoordinatorError: Error, Equatable {
    case partnerKeyUnavailable
    case assetRefMissing
}

@MainActor
@Observable
final class MessagingCoordinator {
    @ObservationIgnored fileprivate let partnership: Partnership
    @ObservationIgnored private let myUserRecordName: String
    @ObservationIgnored private let myDisplayName: String

    /// Public read-only accessor for the current user's CKUserRecord name —
    /// used by `MessageBubbleView` to determine `isMine`.
    var myUserRecordNamePublic: String { myUserRecordName }
    /// Public read-only accessor for the shared crypto session —
    /// used by `RulesCoordinator` so both coordinators share the same key material.
    var cryptoSessionPublic: MessageCryptoSession { cryptoSession }
    @ObservationIgnored private let modelContext: ModelContext
    @ObservationIgnored private let gateway: MessagingGateway
    @ObservationIgnored private let cryptoSession: MessageCryptoSession
    @ObservationIgnored private let notifier: MessageNotifying
    /// Public-DB ping gateway for reliable, full-text alert notifications. nil in tests.
    @ObservationIgnored private let pingGateway: MessagePingGateway?

    private(set) var partnerKeyAvailable: Bool
    /// IDs of messages whose `gateway.saveMessage` call is in-flight.
    /// Views observe this to show a sending indicator.
    private(set) var inFlight: Set<UUID> = []
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "messaging")
    // C5 — UserDefaults key for persisting the CKServerChangeToken between zone-change fetches.
    @ObservationIgnored private static let zoneTokenKey = "com.anishvarghese.Duet.zoneChangeToken"

    init(
        partnership: Partnership,
        myUserRecordName: String,
        myDisplayName: String,
        modelContext: ModelContext,
        gateway: MessagingGateway,
        cryptoSession: MessageCryptoSession,
        notifier: MessageNotifying = SystemMessageNotifier(),
        pingGateway: MessagePingGateway? = nil
    ) {
        self.partnership = partnership
        self.myUserRecordName = myUserRecordName
        self.myDisplayName = myDisplayName
        self.modelContext = modelContext
        self.gateway = gateway
        self.cryptoSession = cryptoSession
        self.notifier = notifier
        self.pingGateway = pingGateway
        self.partnerKeyAvailable = partnership.partnerPublicKey != nil
    }

    // MARK: — Message ping slots (public-DB notification preview)

    /// The inviter's record name namespaces the slot so both phones derive it identically.
    private var pingZoneOwner: String {
        partnership.iAmPartnerA ? myUserRecordName : partnership.partnerZoneOwnerName
    }
    /// This device's own slot — we subscribe here; the partner writes here when they send.
    private var myPingSlot: String {
        "duet-msgping-\(partnership.iAmPartnerA ? "a" : "b")-\(pingZoneOwner)"
    }
    /// The partner's slot — we write here when WE send, to notify them.
    private var partnerPingSlot: String {
        "duet-msgping-\(partnership.iAmPartnerA ? "b" : "a")-\(pingZoneOwner)"
    }
    /// Cap so the encrypted preview + base64 inflation stays under the ~4KB APNs limit;
    /// over this the ping omits the ciphertext and the NSE shows a generic body.
    private static let maxPingCiphertextBytes = 2_500

    /// Persisted "ping subscription is live on this device" flag — survives relaunch so the
    /// local-notification fallback stays suppressed during the cold-start window before
    /// ensureSubscription's network call completes.
    private static let pingSubActiveKey = "com.duet.messaging.pingSubscriptionActive"

    // MARK: — Notification diagnostics (surfaced in PairingDiagnosticsView)
    /// The silent zone subscription that actually drives notifications in Production.
    private(set) var lastZoneSubscriptionStatus = "not attempted"
    private(set) var lastPingSubscriptionStatus = "not attempted"
    private(set) var lastPingWriteStatus = "none yet"
    /// The slot this device listens on for incoming pings (what the partner writes to).
    var pingMySlotPublic: String { myPingSlot }
    /// The slot this device writes to when sending (the partner's listen slot).
    var pingPartnerSlotPublic: String { partnerPingSlot }

    func loadStandaloneThread() async throws -> Thread {
        // After a zone purge (CK31 recovery), stale local threads have divergent UUIDs
        // that don't match what the partner will use. Clear everything so both phones
        // start fresh and converge on the deterministic UUID below.
        if UserDefaults.standard.bool(forKey: "com.duet.messaging.zoneWasPurged") {
            let staleThreads: [Thread] = (try? modelContext.fetch(FetchDescriptor<Thread>())) ?? []
            staleThreads.forEach { modelContext.delete($0) }
            let staleMessages: [Message] = (try? modelContext.fetch(FetchDescriptor<Message>())) ?? []
            staleMessages.forEach { modelContext.delete($0) }
            let staleMemories: [Memory] = (try? modelContext.fetch(FetchDescriptor<Memory>())) ?? []
            staleMemories.forEach { modelContext.delete($0) }
            try? modelContext.save()
            UserDefaults.standard.removeObject(forKey: Self.zoneTokenKey)
            UserDefaults.standard.removeObject(forKey: "com.duet.messaging.zoneWasPurged")
        }
        let standaloneRaw = ThreadParentKind.standalone.rawValue

        // If the symmetric key is unavailable (e.g. keychain errSecDuplicateItem on iOS 26),
        // standaloneThreadID() would fall back to a random UUID. Running the legacy-cleanup
        // fetch below with a random UUID would find and cascade-delete the REAL thread and all
        // its messages. Guard here: when the key is absent, return any existing standalone thread
        // rather than risk destroying it.
        guard let standaloneID = standaloneThreadID() else {
            if let existing = try? modelContext.fetch(
                FetchDescriptor<Thread>(predicate: #Predicate { $0.parentKindRaw == standaloneRaw })
            ).first { return existing }
            throw MessagingCoordinatorError.partnerKeyUnavailable
        }

        // Deterministic UUID derived from the ECDH shared symmetric key + a domain tag.
        // Both phones independently compute the same UUID because X25519 ECDH is symmetric
        // (ECDH(myPriv, partnerPub) == ECDH(partnerPriv, myPub)). This eliminates the race
        // where each phone would otherwise create its own random UUID for "Just Chat".
        if let existing = try modelContext.fetch(
            FetchDescriptor<Thread>(predicate: #Predicate { $0.id == standaloneID })
        ).first { return existing }

        // Delete any legacy standalone thread (wrong UUID from a session before this fix).
        if let legacy = try? modelContext.fetch(
            FetchDescriptor<Thread>(predicate: #Predicate { $0.parentKindRaw == standaloneRaw })
        ).first {
            modelContext.delete(legacy)
            try? modelContext.save()
        }
        // Reset the zone token so the next handleIncomingZoneChange fetches all records from
        // the zone start. Restores messages that were in the zone but lost from local state.
        UserDefaults.standard.removeObject(forKey: Self.zoneTokenKey)
        let thread = Thread(id: standaloneID, parentKindRaw: standaloneRaw, parentID: nil)
        modelContext.insert(thread)
        try modelContext.save()
        try? await gateway.saveThread(envelope(for: thread))
        return thread
    }

    private func standaloneThreadID() -> UUID? {
        guard let key = try? cryptoSession.symmetricKey() else { return nil }
        var input = key.withUnsafeBytes { Data($0) }
        input += Data("duet.standalone.thread.v1".utf8)
        let hash = Array(SHA256.hash(data: input))
        return UUID(uuid: (hash[0], hash[1], hash[2], hash[3],
                           hash[4], hash[5], hash[6], hash[7],
                           hash[8], hash[9], hash[10], hash[11],
                           hash[12], hash[13], hash[14], hash[15]))
    }

    func sendText(_ body: String, to thread: Thread) async throws {
        guard partnerKeyAvailable else { throw MessagingCoordinatorError.partnerKeyUnavailable }
        let plaintext = body.data(using: .utf8) ?? Data()
        let (ciphertext, nonce) = try cryptoSession.seal(plaintext)
        try await persistMessage(
            in: thread,
            kind: .text,
            ciphertext: ciphertext,
            nonce: nonce,
            assetRef: nil,
            assetSize: nil
        )
    }

    func sendVoice(
        fileURL: URL,
        durationSeconds: Double,
        waveform: Data,
        to thread: Thread
    ) async throws {
        guard partnerKeyAvailable else { throw MessagingCoordinatorError.partnerKeyUnavailable }
        let originalSize = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? Int) ?? 0

        let encryptedURL = FileManager.default.temporaryDirectory
            .appending(path: "enc-\(UUID().uuidString).bin")
        // I4 — clean up encrypted temp file on all paths (success and failure).
        defer { try? FileManager.default.removeItem(at: encryptedURL) }
        try await AssetCrypto.encryptFile(at: fileURL, to: encryptedURL, using: cryptoSession.symmetricKey())

        let recordID = try await gateway.saveEncryptedAsset(localFileURL: encryptedURL)

        let meta = VoicePreviewMeta(durationSeconds: durationSeconds, waveform: waveform)
        let (ct, nonce) = try cryptoSession.seal(try meta.encoded())

        try await persistMessage(
            in: thread,
            kind: .voice,
            ciphertext: ct,
            nonce: nonce,
            assetRef: recordID,
            assetSize: originalSize
        )
        // I4 — clean up the original voice recording file after upload.
        try? FileManager.default.removeItem(at: fileURL)
    }

    func sendPhoto(
        imageJPEG: Data,
        thumbnailJPEG: Data,
        width: Int, height: Int,
        to thread: Thread
    ) async throws {
        guard partnerKeyAvailable else { throw MessagingCoordinatorError.partnerKeyUnavailable }

        let plainURL = FileManager.default.temporaryDirectory
            .appending(path: "photo-\(UUID().uuidString).jpg")
        let encryptedURL = FileManager.default.temporaryDirectory
            .appending(path: "photo-enc-\(UUID().uuidString).bin")
        // Always remove both temp files regardless of success/failure —
        // plainURL contains the unencrypted JPEG so must never be left on disk.
        defer {
            try? FileManager.default.removeItem(at: plainURL)
            try? FileManager.default.removeItem(at: encryptedURL)
        }
        try imageJPEG.write(to: plainURL)
        try await AssetCrypto.encryptFile(at: plainURL, to: encryptedURL, using: cryptoSession.symmetricKey())

        let recordID = try await gateway.saveEncryptedAsset(localFileURL: encryptedURL)

        let meta = PhotoPreviewMeta(width: width, height: height, thumbnailJPEG: thumbnailJPEG)
        let (ct, nonce) = try cryptoSession.seal(try meta.encoded())

        try await persistMessage(
            in: thread,
            kind: .photo,
            ciphertext: ct,
            nonce: nonce,
            assetRef: recordID,
            assetSize: imageJPEG.count
        )
    }

    func loadAsset(for message: Message) async throws -> URL {
        guard let recordID = message.assetRef else { throw MessagingCoordinatorError.assetRefMissing }
        let cacheDir = try cacheDirectory()
        let cached = cacheDir.appending(path: "\(message.id.uuidString)")
        if FileManager.default.fileExists(atPath: cached.path) { return cached }

        let encryptedURL = try await gateway.fetchEncryptedAsset(recordID: recordID)
        // I5 — clean up the encrypted temp file after decryption regardless of outcome.
        defer { try? FileManager.default.removeItem(at: encryptedURL) }
        try await AssetCrypto.decryptFile(at: encryptedURL, to: cached, using: cryptoSession.symmetricKey())
        return cached
    }

    private func cacheDirectory() throws -> URL {
        let dir = try FileManager.default
            .url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "MessagingAssets")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func react(_ emoji: String, to message: Message) async throws {
        if let existing = message.reactions?.first(where: { $0.senderUserRecordName == myUserRecordName && $0.emoji == emoji }) {
            message.reactions?.removeAll { $0.id == existing.id }
            modelContext.delete(existing)
            try modelContext.save()
            try await gateway.deleteReaction(id: existing.id)
            return
        }
        let r = Reaction(messageID: message.id, senderUserRecordName: myUserRecordName, emoji: emoji)
        message.reactions?.append(r)
        modelContext.insert(r)
        try modelContext.save()
        try await gateway.saveReaction(ReactionEnvelope(
            id: r.id, messageID: r.messageID,
            senderUserRecordName: r.senderUserRecordName,
            emoji: r.emoji, sentAt: r.sentAt
        ))
    }

    /// Permanently deletes a memory thread and everything in it — locally and on
    /// CloudKit (so it's gone for both partners). Just Chat (standalone) is protected.
    func deleteThread(_ thread: Thread) async throws {
        let standaloneRaw = ThreadParentKind.standalone.rawValue
        guard thread.parentKindRaw != standaloneRaw else { return }
        let threadID = thread.id

        let msgs = (try? modelContext.fetch(FetchDescriptor<Message>(
            predicate: #Predicate { $0.threadID == threadID }
        ))) ?? []

        var recordNames: [String] = [threadID.uuidString]
        for m in msgs {
            recordNames.append(m.id.uuidString)
            if let ref = m.assetRef { recordNames.append(ref) }
            if let rs = m.reactions { recordNames.append(contentsOf: rs.map { $0.id.uuidString }) }
        }
        // A memory thread's parentID is the Memory's id.
        var memoryToDelete: Memory?
        if case .memory(let memID) = ThreadParent(kind: thread.parentKindRaw, id: thread.parentID) {
            recordNames.append(memID.uuidString)
            memoryToDelete = try? modelContext.fetch(FetchDescriptor<Memory>(
                predicate: #Predicate { $0.id == memID }
            )).first
        }

        // Server first — if this throws, local state is left intact so the user can retry.
        try await gateway.deleteThreadRecords(recordNames: recordNames)

        for m in msgs {
            if let rs = m.reactions { rs.forEach { modelContext.delete($0) } }
            modelContext.delete(m)
        }
        if let mem = memoryToDelete { modelContext.delete(mem) }
        modelContext.delete(thread)
        try modelContext.save()
    }

    /// Removes local records the partner deleted (reported by the zone-change fetch).
    private func applyRemoteDeletions(_ recordNames: [String]) {
        let ids = Set(recordNames.compactMap { UUID(uuidString: $0) })
        guard !ids.isEmpty else { return }
        for t in (try? modelContext.fetch(FetchDescriptor<Thread>())) ?? [] where ids.contains(t.id) {
            modelContext.delete(t)
        }
        for m in (try? modelContext.fetch(FetchDescriptor<Message>())) ?? [] where ids.contains(m.id) {
            modelContext.delete(m)
        }
        for mem in (try? modelContext.fetch(FetchDescriptor<Memory>())) ?? [] where ids.contains(mem.id) {
            modelContext.delete(mem)
        }
        for r in (try? modelContext.fetch(FetchDescriptor<Reaction>())) ?? [] where ids.contains(r.id) {
            modelContext.delete(r)
        }
    }

    func decryptedText(for message: Message) -> String? {
        guard message.contentKindRaw == MessageContentKind.text.rawValue else { return nil }
        guard let plain = try? cryptoSession.open(ciphertext: message.ciphertext, nonce: message.nonce) else { return nil }
        return String(data: plain, encoding: .utf8)
    }

    func voicePreviewMeta(for message: Message) -> VoicePreviewMeta? {
        guard message.contentKindRaw == MessageContentKind.voice.rawValue,
              let plain = try? cryptoSession.open(ciphertext: message.ciphertext, nonce: message.nonce),
              let meta = try? VoicePreviewMeta(decoded: plain) else { return nil }
        return meta
    }

    func photoPreviewMeta(for message: Message) -> PhotoPreviewMeta? {
        guard message.contentKindRaw == MessageContentKind.photo.rawValue,
              let plain = try? cryptoSession.open(ciphertext: message.ciphertext, nonce: message.nonce),
              let meta = try? PhotoPreviewMeta(decoded: plain) else { return nil }
        return meta
    }

    private func persistMessage(
        in thread: Thread,
        kind: MessageContentKind,
        ciphertext: Data,
        nonce: Data,
        assetRef: String?,
        assetSize: Int?
    ) async throws {
        let threadName = displayName(for: thread)
        let m = Message(
            threadID: thread.id,
            senderUserRecordName: myUserRecordName,
            senderDisplayName: myDisplayName,
            threadDisplayName: threadName,
            sentAt: Date(),
            contentKindRaw: kind.rawValue,
            ciphertext: ciphertext,
            nonce: nonce,
            assetRef: assetRef,
            assetSize: assetSize
        )
        thread.messages?.append(m)
        thread.messageCount += 1
        thread.lastActivity = m.sentAt
        modelContext.insert(m)
        try modelContext.save()

        inFlight.insert(m.id)
        defer { inFlight.remove(m.id) }

        try await gateway.saveMessage(MessageEnvelope(
            id: m.id, threadID: m.threadID,
            senderUserRecordName: m.senderUserRecordName,
            senderDisplayName: m.senderDisplayName,
            threadDisplayName: m.threadDisplayName,
            sentAt: m.sentAt, contentKindRaw: m.contentKindRaw,
            ciphertext: m.ciphertext, nonce: m.nonce,
            assetRef: m.assetRef, assetSize: m.assetSize
        ))
        // Two notification paths on the RECEIVER side:
        // 1. (primary) the public-DB ping below → alert push → NSE decrypts → banner,
        //    even when their app is force-quit. Build 223 disabled this believing public-DB
        //    query subscriptions are banned in Production — they aren't; the 12/2006 error
        //    means the subscription type was never DEPLOYED to Production (see issues.md
        //    2026-06-12). Works once the schema is re-deployed in the CloudKit Console.
        // 2. (fallback) the silent zone push wakes their app → local notification — only
        //    while the ping subscription isn't confirmed (see notifyForIncoming guard).
        await writePing(for: m, threadName: threadName)
    }

    /// Writes the encrypted preview to the partner's public-DB ping slot so they get a
    /// reliable, full-text alert notification even when their app is closed.
    private func writePing(for m: Message, threadName: String) async {
        guard let pingGateway else { lastPingWriteStatus = "no ping gateway"; return }
        let small = m.ciphertext.count <= Self.maxPingCiphertextBytes
        let env = MessagePingEnv(
            senderDisplayName: myDisplayName,
            threadDisplayName: threadName,
            threadID: m.threadID.uuidString,
            contentKindRaw: m.contentKindRaw,
            ciphertext: small ? m.ciphertext : nil,
            nonce: small ? m.nonce : nil,
            sentAt: m.sentAt
        )
        do {
            try await pingGateway.writePing(env, toSlot: partnerPingSlot)
            lastPingWriteStatus = "✅ wrote → \(partnerPingSlot) at \(Date().formatted(date: .omitted, time: .standard))"
        } catch {
            lastPingWriteStatus = "❌ \(String(describing: error))"
        }
    }

    /// Posts a local notification with the decrypted text for each newly-arrived partner
    /// message (own + undecryptable messages are skipped by `MessageNotificationBuilder`).
    /// Fires when the silent zone push wakes the app in the background.
    private func notifyForIncoming(_ envelopes: [MessageEnvelope]) {
        // When this device's alert-push ping subscription is live, the ping IS the banner —
        // posting a local notification here too would show two banners per message. Keep
        // the local path only as a fallback while the ping subscription isn't confirmed
        // (e.g. before the Production schema deploy). Checks BOTH the in-memory status and
        // the persisted flag: on a cold start this can run before ensureSubscription's
        // network round-trip completes, and only the persisted flag covers that window.
        guard !lastPingSubscriptionStatus.hasPrefix("✅"),
              !UserDefaults.standard.bool(forKey: Self.pingSubActiveKey) else { return }
        for env in envelopes {
            guard let pending = MessageNotificationBuilder.build(
                from: env,
                myUserRecordName: myUserRecordName,
                decrypt: { try cryptoSession.open(ciphertext: $0, nonce: $1) }
            ) else { continue }
            notifier.post(pending)
        }
    }

    private func displayName(for thread: Thread) -> String {
        switch ThreadParent(kind: thread.parentKindRaw, id: thread.parentID) {
        case .standalone: return "Just Chat"
        case .memory(let id):
            let predicate = #Predicate<Memory> { $0.id == id }
            if let memory = try? modelContext.fetch(FetchDescriptor<Memory>(predicate: predicate)).first {
                return memory.title
            }
            return "Memory"
        case .rule(let id):
            let predicate = #Predicate<Rule> { $0.id == id }
            if let rule = try? modelContext.fetch(FetchDescriptor<Rule>(predicate: predicate)).first,
               let tag = RuleTag(rawValue: rule.tagRaw) {
                return "\(tag.displayName) rule"
            }
            return "Rule"
        }
    }

    // C4 — register the silent zone subscription. CloudKit wakes the app in the background →
    // handleIncomingZoneChange syncs + posts a local notification. This is the only
    // Production-viable path for the acceptor (shared DB): query subscriptions aren't allowed
    // on the shared DB, and the public-DB ping is rejected in Production ("attempting to create
    // a subscription in a production container"). Trade-off: a force-quit app won't wake.
    func ensureSubscription() async {
        do {
            try await gateway.ensureMessageSubscription()
            lastZoneSubscriptionStatus = "✅ subscribed"
        } catch {
            lastZoneSubscriptionStatus = "❌ \(String(describing: error))"
        }
        // Alert-push ping subscription on this device's own public-DB slot. Fails with
        // CKError 12/2006 in Production UNTIL the subscription type (created by a Debug
        // build in the Development env) is deployed via CloudKit Console → Deploy Schema
        // Changes — deploy even if the console claims "no changes". Retried every launch,
        // so it goes green on the next app open after the deploy.
        guard let pingGateway else {
            lastPingSubscriptionStatus = "no ping gateway"
            return
        }
        do {
            try await pingGateway.ensurePingSubscription(slotKey: myPingSlot)
            lastPingSubscriptionStatus = "✅ subscribed → \(myPingSlot)"
            // Persisted so notifyForIncoming stays suppressed across launches — the in-memory
            // status raced on cold start and double-bannered each message (see issues.md b256).
            UserDefaults.standard.set(true, forKey: Self.pingSubActiveKey)
        } catch {
            lastPingSubscriptionStatus = "❌ \(String(describing: error))"
            UserDefaults.standard.set(false, forKey: Self.pingSubActiveKey)
        }
    }

    // M5 — refresh partnerKeyAvailable when called externally (e.g. from DuetApp).
    func refreshPartnerKey() {
        partnerKeyAvailable = partnership.partnerPublicKey != nil
    }

    // M3 — last-message preview text for thread list UI.
    func lastMessagePreview(for thread: Thread) -> String {
        let threadID = thread.id
        var descriptor = FetchDescriptor<Message>(
            predicate: #Predicate { $0.threadID == threadID },
            sortBy: [SortDescriptor(\.sentAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        guard let msg = try? modelContext.fetch(descriptor).first else { return "" }
        switch MessageContentKind(rawValue: msg.contentKindRaw) {
        case .text:
            let plain = try? cryptoSession.open(ciphertext: msg.ciphertext, nonce: msg.nonce)
            return plain.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        case .voice: return "🎙 Voice note"
        case .photo: return "📷 Photo"
        default: return ""
        }
    }

    #if DEBUG
    func setPartnerKeyAvailableForTest(_ value: Bool) { partnerKeyAvailable = value }
    #endif

    func createMemory(title: String, emoji: String = "💭") async throws -> Memory {
        let memory = Memory(title: title, emoji: emoji, createdByUserRecordName: myUserRecordName)
        let thread = Thread(parentKindRaw: ThreadParentKind.memory.rawValue, parentID: memory.id)
        memory.thread = thread

        modelContext.insert(memory)
        modelContext.insert(thread)
        try modelContext.save()

        try await gateway.saveThread(envelope(for: thread))
        try await gateway.saveMemory(MemoryEnvelope(
            id: memory.id,
            title: memory.title,
            emoji: memory.emoji,
            createdAt: memory.createdAt,
            createdByUserRecordName: memory.createdByUserRecordName,
            threadID: thread.id
        ))
        return memory
    }

    func handleIncomingZoneChange() async {
        do {
            // C5 — resume from last server change token to avoid full re-fetch on every push.
            let storedToken = UserDefaults.standard.data(forKey: Self.zoneTokenKey)
            let changes = try await gateway.fetchChanges(since: storedToken)
            for env in changes.threads { try upsertThread(env) }
            for env in changes.memories { try upsertMemory(env) }
            // The silent zone push woke us → ingest, then post a local notification for each
            // newly-arrived partner message (the app holds the key and decrypts locally).
            // This replaces the public-DB ping: CloudKit rejects query subscriptions on the
            // public DB in Production, and the shared DB (acceptor) doesn't allow them either.
            var freshlyInserted: [MessageEnvelope] = []
            for env in changes.messages where try upsertMessage(env) { freshlyInserted.append(env) }
            for env in changes.reactions { try upsertReaction(env) }
            applyRemoteDeletions(changes.deletedRecordNames)
            try modelContext.save()
            notifyForIncoming(freshlyInserted)
            // C5 — persist the new server change token for next fetch.
            if let newToken = changes.newToken {
                UserDefaults.standard.set(newToken, forKey: Self.zoneTokenKey)
            }
            // M5 — update partnerKeyAvailable in case the partner key arrived since init.
            partnerKeyAvailable = partnership.partnerPublicKey != nil
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            // fetchChanges throws a raw CKError from recordZoneFetchResultBlock — not wrapped.
            // Token is stale after re-pair (acceptor's sharedDB zone removed + re-added each cycle).
            logger.info("handleIncomingZoneChange: changeTokenExpired — resetting token and retrying")
            UserDefaults.standard.removeObject(forKey: Self.zoneTokenKey)
            await handleIncomingZoneChange()
        } catch MessagingGatewayError.wrapped(let code, _) where code == .changeTokenExpired {
            // Defensive: also catch the wrapped form in case gateway wraps it in a future change.
            logger.info("handleIncomingZoneChange: wrapped changeTokenExpired — resetting token and retrying")
            UserDefaults.standard.removeObject(forKey: Self.zoneTokenKey)
            await handleIncomingZoneChange()
        } catch {
            logger.error("handleIncomingZoneChange failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func upsertThread(_ env: ThreadEnvelope) throws {
        let id = env.id
        let existing = try modelContext.fetch(FetchDescriptor<Thread>(
            predicate: #Predicate { $0.id == id }
        )).first
        if let t = existing {
            t.parentKindRaw = env.parentKindRaw
            t.parentID = env.parentID
            t.lastActivity = env.lastActivity
        } else {
            modelContext.insert(Thread(
                id: env.id,
                parentKindRaw: env.parentKindRaw,
                parentID: env.parentID,
                createdAt: env.createdAt,
                lastActivity: env.lastActivity
            ))
        }
    }

    /// Returns `true` when a new Message was inserted, `false` for a duplicate that
    /// was already present (so callers can avoid re-notifying for it).
    @discardableResult
    private func upsertMessage(_ env: MessageEnvelope) throws -> Bool {
        let id = env.id
        let existing = try modelContext.fetch(FetchDescriptor<Message>(
            predicate: #Predicate { $0.id == id }
        )).first
        guard existing == nil else { return false }
        let m = Message(
            id: env.id, threadID: env.threadID,
            senderUserRecordName: env.senderUserRecordName,
            senderDisplayName: env.senderDisplayName,
            threadDisplayName: env.threadDisplayName,
            sentAt: env.sentAt, contentKindRaw: env.contentKindRaw,
            ciphertext: env.ciphertext, nonce: env.nonce,
            assetRef: env.assetRef, assetSize: env.assetSize
        )
        modelContext.insert(m)

        let threadID = env.threadID
        if let thread = try modelContext.fetch(FetchDescriptor<Thread>(
            predicate: #Predicate { $0.id == threadID }
        )).first {
            thread.messages?.append(m)
            thread.messageCount += 1
            thread.lastActivity = max(thread.lastActivity, env.sentAt)
        }
        return true
    }


    private func upsertMemory(_ env: MemoryEnvelope) throws {
        let id = env.id
        let existing = try modelContext.fetch(FetchDescriptor<Memory>(
            predicate: #Predicate { $0.id == id }
        )).first
        if let mem = existing {
            mem.title = env.title
            mem.emoji = env.emoji
        } else {
            let mem = Memory(
                id: env.id, title: env.title, emoji: env.emoji,
                createdAt: env.createdAt,
                createdByUserRecordName: env.createdByUserRecordName
            )
            modelContext.insert(mem)
            // M1 — link the new Memory to its Thread so the relationship is established.
            let threadID = env.threadID
            if let thread = try modelContext.fetch(FetchDescriptor<Thread>(
                predicate: #Predicate { $0.id == threadID }
            )).first {
                mem.thread = thread
            }
        }
    }

    private func upsertReaction(_ env: ReactionEnvelope) throws {
        let id = env.id
        let existing = try modelContext.fetch(FetchDescriptor<Reaction>(
            predicate: #Predicate { $0.id == id }
        )).first
        if existing != nil { return }
        let r = Reaction(
            id: env.id, messageID: env.messageID,
            senderUserRecordName: env.senderUserRecordName,
            emoji: env.emoji, sentAt: env.sentAt
        )
        modelContext.insert(r)

        let messageID = env.messageID
        if let m = try modelContext.fetch(FetchDescriptor<Message>(
            predicate: #Predicate { $0.id == messageID }
        )).first {
            m.reactions?.append(r)
        }
    }

    private func envelope(for thread: Thread) -> ThreadEnvelope {
        ThreadEnvelope(
            id: thread.id,
            parentKindRaw: thread.parentKindRaw,
            parentID: thread.parentID,
            createdAt: thread.createdAt,
            lastActivity: thread.lastActivity
        )
    }
}
