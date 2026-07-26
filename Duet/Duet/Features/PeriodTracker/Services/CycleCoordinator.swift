// Duet/Duet/Duet/Features/PeriodTracker/Services/CycleCoordinator.swift
import CloudKit
import Foundation
import OSLog
import SwiftData

@MainActor
@Observable
final class CycleCoordinator {
    let myUserID: String
    let myDisplayName: String
    /// Derived from Partnership in the builder (iAmPartnerA → partnerBDisplayName, else partnerADisplayName).
    let partnerDisplayName: String
    let cryptoSession: MessageCryptoSession
    private let gateway: CycleGateway
    private let modelContext: ModelContext
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "cycle")

    /// Decrypted payload cache — views never read raw ciphertext.
    private(set) var decryptedPayloads: [UUID: CycleEventPayload] = [:]
    /// Mirrors the partner's synced CycleSettings.shareWithPartner. Drives Private Mode.
    private(set) var partnerSharingEnabled: Bool = true
    /// Populated on first handleIncomingZoneChange — ownerUserID from partner's CycleSettings.
    private(set) var resolvedPartnerUserID: String = ""
    private(set) var error: Error?

    private var changeTokenKey: String { "duet.cycle.changeToken.\(myUserID)" }

    init(
        modelContext: ModelContext,
        gateway: CycleGateway,
        cryptoSession: MessageCryptoSession,
        myUserID: String,
        myDisplayName: String,
        partnerDisplayName: String
    ) {
        self.modelContext = modelContext
        self.gateway = gateway
        self.cryptoSession = cryptoSession
        self.myUserID = myUserID
        self.myDisplayName = myDisplayName
        self.partnerDisplayName = partnerDisplayName
    }

    // MARK: - Subscription

    func ensureSubscription() async throws {
        try await gateway.ensureSubscription()
    }

    // MARK: - Settings

    /// Creates ONE CycleSettings (local user only) if none exists. Partner's arrives via zone change.
    @discardableResult
    func setupIfNeeded() throws -> CycleSettings {
        let uid = myUserID
        let existing = try modelContext.fetch(
            FetchDescriptor<CycleSettings>(predicate: #Predicate { $0.ownerUserID == uid })
        )
        if let s = existing.first { return s }
        let s = CycleSettings()
        s.ownerUserID = myUserID
        s.createdAt = Date()
        modelContext.insert(s)
        try modelContext.save()
        return s
    }

    func mySettings() -> CycleSettings? {
        let uid = myUserID
        return try? modelContext.fetch(
            FetchDescriptor<CycleSettings>(predicate: #Predicate { $0.ownerUserID == uid })
        ).first
    }

    func partnerSettings() -> CycleSettings? {
        // ownerUserID != myUserID — only two partners share the zone.
        let uid = myUserID
        return try? modelContext.fetch(
            FetchDescriptor<CycleSettings>(predicate: #Predicate { $0.ownerUserID != uid })
        ).first
    }

    func updateSettings(_ settings: CycleSettings) async throws {
        try modelContext.save()
        try await gateway.saveSettings(envelope(for: settings))
    }

    /// Persists settings changes to SwiftData only — no CloudKit. Use when you need
    /// the local context to reflect the change immediately before any async work.
    func saveSettingsLocally(_ settings: CycleSettings) throws {
        try modelContext.save()
    }

    /// Pushes settings to the CloudKit gateway only — assumes local save already done.
    func pushSettingsToGateway(_ settings: CycleSettings) async throws {
        try await gateway.saveSettings(envelope(for: settings))
    }

    // MARK: - Events

    func logPeriodStart(date: Date) async throws {
        try await createEvent(type: .periodStart, date: date, payload: CycleEventPayload())
    }

    func logPeriodEnd(date: Date) async throws {
        try await createEvent(type: .periodEnd, date: date, payload: CycleEventPayload())
    }

    /// Fetch-before-insert on (ownerUserID, eventDate, typeRaw == "dailyLog"). One row per person per day.
    func upsertDailyLog(date: Date, payload: CycleEventPayload) async throws {
        let startOfDay = Calendar.current.startOfDay(for: date)
        let uid = myUserID
        let logRaw = CycleEventType.dailyLog.rawValue
        let existing = try modelContext.fetch(
            FetchDescriptor<CycleEvent>(predicate: #Predicate {
                $0.ownerUserID == uid && $0.eventDate == startOfDay && $0.typeRaw == logRaw
            })
        )
        let (cipher, nonce) = try seal(payload)
        let event: CycleEvent
        if let e = existing.first {
            event = e
        } else {
            event = CycleEvent()
            event.id = UUID()
            event.ownerUserID = myUserID
            event.eventDate = startOfDay
            event.typeRaw = logRaw
            event.createdAt = Date()
            modelContext.insert(event)
        }
        event.payloadCiphertext = cipher
        event.payloadNonce = nonce
        try modelContext.save()
        decryptedPayloads[event.id] = payload
        try await gateway.saveEvent(envelope(for: event))
    }

    private func createEvent(type: CycleEventType, date: Date, payload: CycleEventPayload) async throws {
        let startOfDay = Calendar.current.startOfDay(for: date)
        let (cipher, nonce) = try seal(payload)
        let event = CycleEvent()
        event.id = UUID()
        event.ownerUserID = myUserID
        event.eventDate = startOfDay
        event.typeRaw = type.rawValue
        event.createdAt = Date()
        event.payloadCiphertext = cipher
        event.payloadNonce = nonce
        modelContext.insert(event)
        try modelContext.save()
        decryptedPayloads[event.id] = payload
        try await gateway.saveEvent(envelope(for: event))
    }

    // MARK: - Fetch helpers

    func myEvents() -> [CycleEvent] {
        let uid = myUserID
        return (try? modelContext.fetch(
            FetchDescriptor<CycleEvent>(predicate: #Predicate { $0.ownerUserID == uid })
        )) ?? []
    }

    func partnerEvents() -> [CycleEvent] {
        // ownerUserID != myUserID — unambiguous since only two partners share the zone.
        let uid = myUserID
        return (try? modelContext.fetch(
            FetchDescriptor<CycleEvent>(predicate: #Predicate { $0.ownerUserID != uid })
        )) ?? []
    }

    private func events(for ownerID: String) -> [CycleEvent] {
        (try? modelContext.fetch(
            FetchDescriptor<CycleEvent>(predicate: #Predicate { $0.ownerUserID == ownerID })
        )) ?? []
    }

    private func settingsFor(ownerID: String) -> CycleSettings? {
        try? modelContext.fetch(
            FetchDescriptor<CycleSettings>(predicate: #Predicate { $0.ownerUserID == ownerID })
        ).first
    }

    func decryptedPayload(for event: CycleEvent) -> CycleEventPayload {
        if let cached = decryptedPayloads[event.id] { return cached }
        // Only cache on success — don't permanently cache an empty payload caused by
        // a transient keychain/crypto failure (known pitfall: symmetricKey() may throw
        // early in the session before keys are available).
        if let decoded = try? open(ciphertext: event.payloadCiphertext, nonce: event.payloadNonce) {
            decryptedPayloads[event.id] = decoded
            return decoded
        }
        return CycleEventPayload()
    }

    // MARK: - Predictions

    func predictions(for ownerID: String) -> CyclePredictions? {
        guard let s = settingsFor(ownerID: ownerID) else { return nil }
        return CyclePredictionEngine.predictions(events: events(for: ownerID), settings: s)
    }

    func currentPhase(for ownerID: String) -> CyclePhase? {
        guard let s = settingsFor(ownerID: ownerID) else { return nil }
        let evs = events(for: ownerID)
        // No period ever logged → there's no real cycle phase to report. Returning a
        // phase here showed a misleading "Follicular" card before any data existed.
        guard evs.contains(where: { $0.typeRaw == CycleEventType.periodStart.rawValue }) else { return nil }
        return CyclePredictionEngine.currentPhase(events: evs, settings: s, today: Date())
    }

    // MARK: - Care card

    /// Partner-facing care card for the given date based on the partner's cycle.
    func partnerCareCard(for date: Date) -> CareCard? {
        guard partnerSharingEnabled,
              let ps = partnerSettings(),
              ps.partnerCareCardsEnabled else { return nil }

        // Need partner's ownerUserID to get predictions — use resolvedPartnerUserID if available,
        // otherwise fall back to partnerSettings().ownerUserID.
        let partnerOwnerID = resolvedPartnerUserID.isEmpty
            ? (partnerSettings()?.ownerUserID ?? "")
            : resolvedPartnerUserID
        guard !partnerOwnerID.isEmpty,
              let p = predictions(for: partnerOwnerID) else { return nil }

        let cal = Calendar.current
        let day = cal.startOfDay(for: date)
        let starts = partnerEvents()
            .filter { $0.typeRaw == CycleEventType.periodStart.rawValue }
            .map { cal.startOfDay(for: $0.eventDate) }
            .sorted()

        // Period started today
        if starts.contains(day) {
            return CareCard(
                trigger: .periodStarted,
                title: "Her period started today",
                subtitle: "Be gentle and present.",
                actions: [.message(prefill: "Thinking of you today 💛"), .addSupplies, .takeChore]
            )
        }
        // Period late 3+ days
        if let next = p.predictedNextPeriod,
           let daysLate = cal.dateComponents([.day], from: next, to: day).day,
           daysLate >= 3,
           !starts.contains(where: { $0 > next }) {
            return CareCard(
                trigger: .periodLate,
                title: "Her period is \(daysLate) days late",
                subtitle: "A gentle check-in might help.",
                actions: [.message(prefill: "How are you feeling?")]
            )
        }
        // TTC fertile window
        if ps.ttcModeEnabled,
           let fs = p.fertileWindowStart, let fe = p.fertileWindowEnd,
           day >= fs && day <= fe {
            return CareCard(
                trigger: .fertileWindow,
                title: "Fertile window open",
                subtitle: "A good few days to connect.",
                actions: [.message(prefill: "Date night? 💕")]
            )
        }
        // PMS window
        if let ps2 = p.pmsWindowStart, let pe = p.pmsWindowEnd,
           day >= ps2 && day <= pe {
            return CareCard(
                trigger: .pmsWindow,
                title: "PMS window this week",
                subtitle: "Small acts of care go a long way.",
                actions: [.message(prefill: "Anything I can do for you this week?"), .takeChore]
            )
        }
        return nil
    }

    // MARK: - Zone change

    func handleIncomingZoneChange() async {
        let tokenData = UserDefaults.standard.data(forKey: changeTokenKey)
        do {
            let result = try await gateway.fetchChanges(since: tokenData)
            for env in result.upsertedEvents { try upsertEvent(from: env) }
            for env in result.upsertedSettings {
                try upsertSettings(from: env)
                // Capture partner's ownerUserID when their settings first arrive.
                if env.ownerUserID != myUserID && resolvedPartnerUserID.isEmpty {
                    resolvedPartnerUserID = env.ownerUserID
                }
            }
            for id in result.deletedIDs { deleteLocalEvent(id: id) }
            if let newToken = result.newToken {
                UserDefaults.standard.set(newToken, forKey: changeTokenKey)
            }
            // Refresh Private Mode flag from partner's synced settings.
            if let ps = partnerSettings() {
                partnerSharingEnabled = ps.shareWithPartner
            }
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            UserDefaults.standard.removeObject(forKey: changeTokenKey)
            await handleIncomingZoneChange()
        } catch {
            self.error = error
            logger.error("cycle handleIncomingZoneChange failed: \(error, privacy: .public)")
        }
    }

    func clearCache() {
        decryptedPayloads.removeAll()
    }

    // MARK: - Crypto

    private func seal(_ payload: CycleEventPayload) throws -> (Data, Data) {
        let json = try JSONEncoder().encode(payload)
        return try cryptoSession.seal(json)
    }

    private func open(ciphertext: Data, nonce: Data) throws -> CycleEventPayload {
        guard !ciphertext.isEmpty else { return CycleEventPayload() }
        let json = try cryptoSession.open(ciphertext: ciphertext, nonce: nonce)
        return try JSONDecoder().decode(CycleEventPayload.self, from: json)
    }

    // MARK: - Upsert from envelopes

// MARK: - Solo backfill

    /// One-time solo→paired backfill: stamps owner IDs, re-encrypts solo-key payloads
    /// with the couple's shared key, then pushes my events + settings. Idempotent.
    func soloBackfill(soloSession: MessageCryptoSession?) async -> Bool {
        let events = (try? modelContext.fetch(FetchDescriptor<CycleEvent>())) ?? []
        for event in events {
            if event.ownerUserID.isEmpty { event.ownerUserID = myUserID }
            guard event.ownerUserID == myUserID, !event.payloadCiphertext.isEmpty else { continue }
            if (try? cryptoSession.open(ciphertext: event.payloadCiphertext, nonce: event.payloadNonce)) == nil,
               let solo = soloSession,
               let plain = try? solo.open(ciphertext: event.payloadCiphertext, nonce: event.payloadNonce),
               let sealed = try? cryptoSession.seal(plain) {
                event.payloadCiphertext = sealed.ciphertext
                event.payloadNonce = sealed.nonce
            }
        }
        let settings = (try? modelContext.fetch(FetchDescriptor<CycleSettings>())) ?? []
        for s in settings where s.ownerUserID.isEmpty { s.ownerUserID = myUserID }
        try? modelContext.save()
        var ok = true
        for event in events where event.ownerUserID == myUserID {
            do { try await gateway.saveEvent(envelope(for: event)) } catch { ok = false }
        }
        for s in settings where s.ownerUserID == myUserID {
            do { try await gateway.saveSettings(envelope(for: s)) } catch { ok = false }
        }
        return ok
    }

        private func upsertEvent(from env: CycleEventEnvelope) throws {
        let id = env.id
        let existing = try modelContext.fetch(
            FetchDescriptor<CycleEvent>(predicate: #Predicate { $0.id == id })
        )
        let event: CycleEvent
        if let e = existing.first {
            event = e
        } else {
            event = CycleEvent()
            event.id = env.id
            modelContext.insert(event)
        }
        event.ownerUserID = env.ownerUserID
        event.eventDate = env.eventDate
        event.typeRaw = env.typeRaw
        event.createdAt = env.createdAt
        event.payloadCiphertext = env.payloadCiphertext
        event.payloadNonce = env.payloadNonce
        try modelContext.save()
        // Only cache on success — don't permanently cache empty payload on transient crypto failure.
        if let decoded = try? open(ciphertext: env.payloadCiphertext, nonce: env.payloadNonce) {
            decryptedPayloads[env.id] = decoded
        }
    }

    private func upsertSettings(from env: CycleSettingsEnvelope) throws {
        let id = env.id
        let existing = try modelContext.fetch(
            FetchDescriptor<CycleSettings>(predicate: #Predicate { $0.id == id })
        )
        let s: CycleSettings
        if let e = existing.first {
            s = e
        } else {
            s = CycleSettings()
            s.id = env.id
            modelContext.insert(s)
        }
        s.ownerUserID = env.ownerUserID
        s.tracksOwnCycle = env.tracksOwnCycle
        s.setupCompleted = env.setupCompleted
        s.averageCycleLength = env.averageCycleLength
        s.averagePeriodLength = env.averagePeriodLength
        s.ttcModeEnabled = env.ttcModeEnabled
        s.shareWithPartner = env.shareWithPartner
        s.showOnSharedCalendar = env.showOnSharedCalendar
        s.partnerCareCardsEnabled = env.partnerCareCardsEnabled
        s.partnerNotifyPeriodStart = env.partnerNotifyPeriodStart
        s.partnerNotifyFertileWindow = env.partnerNotifyFertileWindow
        s.createdAt = env.createdAt
        try modelContext.save()
    }

    private func deleteLocalEvent(id: UUID) {
        if let e = try? modelContext.fetch(
            FetchDescriptor<CycleEvent>(predicate: #Predicate { $0.id == id })
        ).first {
            modelContext.delete(e)
            decryptedPayloads.removeValue(forKey: id)
            try? modelContext.save()
        }
    }

    // MARK: - Envelopes

    private func envelope(for event: CycleEvent) -> CycleEventEnvelope {
        CycleEventEnvelope(
            id: event.id,
            ownerUserID: event.ownerUserID,
            eventDate: event.eventDate,
            typeRaw: event.typeRaw,
            createdAt: event.createdAt,
            payloadCiphertext: event.payloadCiphertext,
            payloadNonce: event.payloadNonce
        )
    }

    private func envelope(for s: CycleSettings) -> CycleSettingsEnvelope {
        CycleSettingsEnvelope(
            id: s.id,
            ownerUserID: s.ownerUserID,
            tracksOwnCycle: s.tracksOwnCycle,
            setupCompleted: s.setupCompleted,
            averageCycleLength: s.averageCycleLength,
            averagePeriodLength: s.averagePeriodLength,
            ttcModeEnabled: s.ttcModeEnabled,
            shareWithPartner: s.shareWithPartner,
            showOnSharedCalendar: s.showOnSharedCalendar,
            partnerCareCardsEnabled: s.partnerCareCardsEnabled,
            partnerNotifyPeriodStart: s.partnerNotifyPeriodStart,
            partnerNotifyFertileWindow: s.partnerNotifyFertileWindow,
            createdAt: s.createdAt
        )
    }
}

// MARK: - Care card types

struct CareCard: Equatable, Sendable {
    let trigger: CareCardTrigger
    let title: String
    let subtitle: String
    let actions: [CareAction]
}

enum CareCardTrigger: String, Sendable {
    case periodStarted
    case pmsWindow
    case fertileWindow
    case periodLate
}

struct CareAction: Equatable, Sendable {
    let type: CareActionType
    let prefill: String

    static func message(prefill: String) -> CareAction { CareAction(type: .message, prefill: prefill) }
    static let addSupplies = CareAction(type: .addSupplies, prefill: "")
    static let takeChore = CareAction(type: .takeChore, prefill: "")
}

enum CareActionType: String, Sendable {
    case message
    case addSupplies
    case takeChore
}
