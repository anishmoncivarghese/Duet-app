import CloudKit
import Foundation
import OSLog
import SwiftData

@MainActor
@Observable
final class CalendarCoordinator {
    private let modelContext: ModelContext
    private let gateway: CalendarGateway
    private let pingGateway: CalendarPingGateway?
    private let iAmPartnerA: Bool
    private let zoneOwner: String
    private let myDisplayName: String
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "calendar")
    /// Incremental-fetch token — without it partner deletions never propagate
    /// (a nil-token fetch returns the full record set and no tombstones).
    private let changeTokenKey = "duet.calendar.changeToken"
    /// Event IDs whose CloudKit upload failed (e.g. offline) — re-pushed on the next
    /// zone change / calendar open. Without this, a failed upload silently strands the
    /// event on this device forever (2026-06-12 "Test plan" incident).
    private let pendingPushKey = "duet.calendar.pendingPush"
    /// One reconcile per coordinator lifetime — see reconcileMissingEvents().
    private var didReconcile = false
    private(set) var lastPingSubscriptionStatus = "not attempted"
    /// The public-DB slot this device subscribes to for the partner's calendar pings.
    var pingMySlotPublic: String {
        zoneOwner.isEmpty ? "—" : CalendarPingSlots.mySlot(iAmPartnerA: iAmPartnerA, zoneOwner: zoneOwner)
    }

    init(modelContext: ModelContext,
         gateway: CalendarGateway,
         pingGateway: CalendarPingGateway? = nil,
         iAmPartnerA: Bool = true,
         zoneOwner: String = "",
         myDisplayName: String = "") {
        self.modelContext = modelContext
        self.gateway = gateway
        self.pingGateway = pingGateway
        self.iAmPartnerA = iAmPartnerA
        self.zoneOwner = zoneOwner
        self.myDisplayName = myDisplayName
    }

    func saveEvent(_ event: CalendarEvent) async throws {
        if event.modelContext == nil { modelContext.insert(event) }
        try modelContext.save()
        do {
            try await gateway.saveEvent(envelope(for: event))
            clearPendingPush(event.id)
            logger.info("🗓CAL saved \(event.id.uuidString, privacy: .public)")
            if let pingGateway, !zoneOwner.isEmpty {
                let slot = CalendarPingSlots.partnerSlot(iAmPartnerA: iAmPartnerA, zoneOwner: zoneOwner)
                let env = CalendarPingEnv(adderDisplayName: myDisplayName, sentAt: Date())
                Task { try? await pingGateway.writePing(env, toSlot: slot) }
            }
        } catch {
            markPendingPush(event.id)
            logger.error("saveEvent upload failed, queued for re-push: \(error, privacy: .public)")
            await CalendarNotificationService.schedule(event)
            throw error
        }
        await CalendarNotificationService.schedule(event)
        Task { try? await CalendarExportService.export(event) }
    }

    func deleteEvent(_ event: CalendarEvent) async throws {
        let eventID = event.id
        CalendarNotificationService.cancel(eventID: eventID)
        modelContext.delete(event)
        try modelContext.save()
        Task { try? await CalendarExportService.remove(eventID: eventID) }
        try await gateway.deleteEvent(id: eventID)
    }

    /// Detects "ghost" events — default-initialized rows with BOTH an empty title AND no
    /// creator — and logs them WITHOUT deleting. The CloudKit mirror imports the gateway's
    /// own Duet-zone records as ghosts and links the pair; deleting the local ghost can
    /// delete the REAL event's record from CloudKit for both partners (issues.md 2026-07-03).
    /// Ghosts stay hidden by the day-view display filter.
    func logGhostEvents() {
        let all = (try? modelContext.fetch(FetchDescriptor<CalendarEvent>())) ?? []
        let ghosts = all.filter {
            $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            $0.addedByUserID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !ghosts.isEmpty else { return }
        let ids = ghosts.map(\.id.uuidString).joined(separator: ",")
        logger.info("🗓CAL ghosts present (hidden, NOT deleted): \(ghosts.count) [\(ids, privacy: .public)]")
    }

    func handleIncomingZoneChange() async {
        await repushPendingEvents()
        do {
            let token = UserDefaults.standard.data(forKey: changeTokenKey)
            let changes = try await gateway.fetchChanges(since: token)
            logger.info("🗓CAL fetchChanges: \(changes.upserted.count) upserted, \(changes.deletedIDs.count) tombstones")
            for id in changes.deletedIDs {
                logger.warning("🗓CAL tombstone received → will delete local row \(id.uuidString, privacy: .public) (verify this deletion is expected)")
            }
            for env in changes.upserted { try upsertEvent(env) }
            for id in changes.deletedIDs { try deleteLocalEvent(id: id) }
            try modelContext.save()
            if let newToken = changes.newToken {
                UserDefaults.standard.set(newToken, forKey: changeTokenKey)
            }
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            UserDefaults.standard.removeObject(forKey: changeTokenKey)
            await handleIncomingZoneChange()
        } catch {
            logger.error("calendar handleIncomingZoneChange failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// Add-only self-healing: fetches the full zone snapshot (`since: nil`) and re-inserts
    /// any event that exists in the cloud but is missing locally (mirroring-reset row loss,
    /// issues.md 2026-06-13). Never overwrites existing rows, never deletes, and does NOT
    /// advance the stored change token — jumping the token past an unseen tombstone would
    /// leave zombie rows for the next incremental fetch to miss. Runs at most once per
    /// coordinator lifetime (≈ app launch): a full snapshot on every calendar open would
    /// double CloudKit traffic on a throttle-prone container (issues.md 2026-06-07).
    func reconcileMissingEvents() async {
        guard !didReconcile else { return }
        didReconcile = true
        do {
            let snapshot = try await gateway.fetchChanges(since: nil)
            var restored = 0
            for env in snapshot.upserted {
                let id = env.id
                let exists = try modelContext.fetch(
                    FetchDescriptor<CalendarEvent>(predicate: #Predicate { $0.id == id })
                ).first != nil
                guard !exists else { continue }
                try upsertEvent(env)
                restored += 1
                logger.warning("🗓CAL reconcile restored missing event \(id.uuidString, privacy: .public)")
            }
            if restored > 0 { try modelContext.save() }
            logger.info("🗓CAL reconcile: \(snapshot.upserted.count) in cloud, \(restored) restored")
        } catch {
            logger.error("🗓CAL reconcile failed: \(String(describing: error), privacy: .public)")
        }
    }

    // MARK: - Pending-push retry queue

    private func markPendingPush(_ id: UUID) {
        var ids = UserDefaults.standard.stringArray(forKey: pendingPushKey) ?? []
        if !ids.contains(id.uuidString) { ids.append(id.uuidString) }
        UserDefaults.standard.set(ids, forKey: pendingPushKey)
    }

    private func clearPendingPush(_ id: UUID) {
        var ids = UserDefaults.standard.stringArray(forKey: pendingPushKey) ?? []
        ids.removeAll { $0 == id.uuidString }
        UserDefaults.standard.set(ids, forKey: pendingPushKey)
    }

    private func repushPendingEvents() async {
        let ids = UserDefaults.standard.stringArray(forKey: pendingPushKey) ?? []
        guard !ids.isEmpty else { return }
        var remaining: [String] = []
        for s in ids {
            guard let id = UUID(uuidString: s),
                  let event = try? modelContext.fetch(
                      FetchDescriptor<CalendarEvent>(predicate: #Predicate { $0.id == id })
                  ).first else { continue }   // row deleted since — drop from queue
            do {
                try await gateway.saveEvent(envelope(for: event))
            } catch {
                remaining.append(s)
            }
        }
        UserDefaults.standard.set(remaining, forKey: pendingPushKey)
    }

    func ensureSubscription() async {
        try? await gateway.ensureSubscription()
    }

    func ensurePingSubscription() async {
        guard let pingGateway, !zoneOwner.isEmpty else {
            lastPingSubscriptionStatus = "no ping gateway"
            return
        }
        let slot = CalendarPingSlots.mySlot(iAmPartnerA: iAmPartnerA, zoneOwner: zoneOwner)
        do {
            try await pingGateway.ensurePingSubscription(slotKey: slot)
            lastPingSubscriptionStatus = "✅ subscribed → \(slot)"
        } catch {
            lastPingSubscriptionStatus = "❌ \(String(describing: error))"
        }
    }

    private func upsertEvent(_ env: CalendarEventEnvelope) throws {
        let id = env.id
        // Mirroring resets can leave several rows sharing one id (never deleted — display
        // surfaces dedupe them, issues.md 2026-07-05). Apply incoming fields to ALL copies
        // so whichever one renders is never stale.
        let existing = try modelContext.fetch(
            FetchDescriptor<CalendarEvent>(predicate: #Predicate { $0.id == id })
        )
        if !existing.isEmpty {
            for row in existing {
                row.title = env.title
                row.startDate = env.startDate
                row.endDate = env.endDate
                row.isAllDay = env.isAllDay
                row.repeatsYearly = env.repeatsYearly
                row.location = env.location
                row.note = env.note
                row.addedByUserID = env.addedByUserID
                row.addedByName = env.addedByName
                row.reminderMinutesBefore = env.reminderMinutesBefore
            }
        } else {
            let event = CalendarEvent()
            event.id = env.id
            event.title = env.title
            event.startDate = env.startDate
            event.endDate = env.endDate
            event.isAllDay = env.isAllDay
            event.repeatsYearly = env.repeatsYearly
            event.location = env.location
            event.note = env.note
            event.addedByUserID = env.addedByUserID
            event.addedByName = env.addedByName
            event.reminderMinutesBefore = env.reminderMinutesBefore
            event.createdAt = env.createdAt
            modelContext.insert(event)
        }
    }

    private func deleteLocalEvent(id: UUID) throws {
        // Tombstone-driven (the record is already gone from the zone) — remove EVERY
        // local copy of the id, else a mirror-reset duplicate survives forever.
        let rows = try modelContext.fetch(
            FetchDescriptor<CalendarEvent>(predicate: #Predicate { $0.id == id })
        )
        guard !rows.isEmpty else { return }
        CalendarNotificationService.cancel(eventID: id)
        for event in rows { modelContext.delete(event) }
    }

    private func envelope(for event: CalendarEvent) -> CalendarEventEnvelope {
        CalendarEventEnvelope(
            id: event.id,
            title: event.title,
            startDate: event.startDate,
            endDate: event.endDate,
            isAllDay: event.isAllDay,
            repeatsYearly: event.repeatsYearly,
            location: event.location,
            note: event.note,
            addedByUserID: event.addedByUserID,
            addedByName: event.addedByName,
            reminderMinutesBefore: event.reminderMinutesBefore,
            createdAt: event.createdAt
        )
    }

    // MARK: - Solo backfill

    /// One-time solo→paired backfill: pushes every locally-created event. Idempotent.
    func soloBackfill() async -> Bool {
        var ok = true
        for event in (try? modelContext.fetch(FetchDescriptor<CalendarEvent>())) ?? [] {
            do { try await gateway.saveEvent(envelope(for: event)) } catch { ok = false }
        }
        return ok
    }
}
