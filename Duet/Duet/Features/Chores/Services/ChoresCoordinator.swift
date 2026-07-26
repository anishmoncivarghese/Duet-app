// Duet/Duet/Features/Chores/Services/ChoresCoordinator.swift
import CloudKit
import Foundation
import OSLog
import SwiftData
import UIKit

@MainActor
@Observable
final class ChoresCoordinator {
    private let modelContext: ModelContext
    private let gateway: ChoresGateway
    private let iAmPartnerA: Bool
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "chores")

    init(modelContext: ModelContext, gateway: ChoresGateway, iAmPartnerA: Bool) {
        self.modelContext = modelContext
        self.gateway = gateway
        self.iAmPartnerA = iAmPartnerA
    }

    // MARK: — Chore CRUD

    func createChore(
        title: String,
        cadence: ChoreCadence,
        timeOfDay: ChoreTimeOfDay,
        assignedToPartnerA: Bool,
        altStartsWithPartnerA: Bool,
        difficulty: ChoreDifficulty,
        reminderMinutesSinceMidnight: Int
    ) async throws {
        let cal = Calendar.current
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let now = Date()
        let localComps = cal.dateComponents([.year, .month, .day], from: now)
        let chore = Chore(
            title: title,
            cadence: cadence,
            difficulty: difficulty,
            timeOfDay: timeOfDay,
            assignedToPartnerA: assignedToPartnerA,
            altStartsWithPartnerA: altStartsWithPartnerA,
            altReferenceDate: utcCal.date(from: localComps) ?? now,
            weekday: cal.component(.weekday, from: now),
            monthDay: cal.component(.day, from: now),
            reminderMinutesSinceMidnight: reminderMinutesSinceMidnight
        )
        modelContext.insert(chore)
        try modelContext.save()
        try? ChoreScheduler(context: modelContext).run()
        try await pushChore(chore)
    }

    func editChore(
        _ chore: Chore,
        title: String,
        cadence: ChoreCadence,
        timeOfDay: ChoreTimeOfDay,
        assignedToPartnerA: Bool,
        altStartsWithPartnerA: Bool,
        difficulty: ChoreDifficulty,
        reminderMinutesSinceMidnight: Int
    ) async throws {
        let choreId = chore.id
        let today = Calendar.current.startOfDay(for: Date())
        let futureIncomplete = (try? modelContext.fetch(FetchDescriptor<ChoreInstance>(
            predicate: #Predicate { $0.choreId == choreId && $0.dueDate >= today && $0.completedAt == nil }
        ))) ?? []
        futureIncomplete.forEach { modelContext.delete($0) }

        chore.title = title
        chore.cadenceRaw = cadence.rawValue
        chore.timeOfDayRaw = timeOfDay.rawValue
        chore.assignedToPartnerA = assignedToPartnerA
        chore.altStartsWithPartnerA = altStartsWithPartnerA
        chore.difficultyRaw = difficulty.rawValue
        chore.reminderMinutesSinceMidnight = reminderMinutesSinceMidnight
        try modelContext.save()
        try? ChoreScheduler(context: modelContext).run()
        try await pushChore(chore)
    }

    func deleteChore(_ chore: Chore) async throws {
        // Prune this device's incomplete instances (today + future) so the deleted chore
        // leaves the list immediately — the partner side prunes in upsertChore when the
        // isActive=false update syncs. Completed instances and ledger points are kept.
        let choreId = chore.id
        let today = Calendar.current.startOfDay(for: Date())
        let pending = (try? modelContext.fetch(FetchDescriptor<ChoreInstance>(
            predicate: #Predicate { $0.choreId == choreId && $0.dueDate >= today && $0.completedAt == nil }
        ))) ?? []
        pending.forEach { modelContext.delete($0) }
        chore.isActive = false
        try modelContext.save()
        try await pushChore(chore)
    }

    /// Uploads a chore, queueing it for re-push on failure (e.g. offline) so the
    /// record can't silently strand on this device — the local row already saved.
    private func pushChore(_ chore: Chore) async throws {
        do {
            try await gateway.saveChore(choreEnvelope(for: chore))
            Self.clearPendingPush(chore.id)
        } catch {
            Self.markPendingPush(chore.id)
            logger.error("chore upload failed, queued for re-push: \(error, privacy: .public)")
            throw error
        }
    }

    // MARK: — Completion

    func markComplete(_ instance: ChoreInstance, proofPhoto: UIImage? = nil) async throws {
        guard instance.completedAt == nil else { return }
        let instanceId = instance.id
        let existing = try modelContext.fetch(FetchDescriptor<PointsLedgerEntry>(
            predicate: #Predicate { $0.choreInstanceId == instanceId }
        ))
        guard existing.isEmpty else { return }

        instance.completedAt = Date()
        instance.completedByPartnerA = iAmPartnerA
        let isBonus = iAmPartnerA != instance.assignedToPartnerA
        let base = instance.difficulty.points
        instance.pointsAwarded = isBonus ? Int((Double(base) * 1.5).rounded()) : base
        if let photo = proofPhoto { instance.proofPhotoData = compressed(photo) }

        let entry = PointsLedgerEntry(
            earnedByPartnerA: iAmPartnerA,
            points: instance.pointsAwarded,
            choreTitle: instance.choreTitle,
            choreInstanceId: instance.id,
            isBonus: isBonus
        )
        modelContext.insert(entry)

        let nudge = NudgeEvent(
            choreInstanceId: instance.id,
            choreTitle: instance.choreTitle,
            sentByPartnerA: iAmPartnerA,
            isCompletion: true
        )
        modelContext.insert(nudge)
        try modelContext.save()

        try await gateway.saveChoreInstance(instanceEnvelope(for: instance))
        try await gateway.savePointsEntry(pointsEnvelope(for: entry))
        try await gateway.saveNudgeEvent(nudgeEnvelope(for: nudge))
    }

    /// Dismisses an overdue instance WITHOUT awarding points: marked completed-with-zero
    /// (no ledger entry, no nudge) so the dismissal syncs to the partner through the
    /// existing completion fields — the schema has no separate "discarded" field and
    /// Production schema is locked.
    func discardOverdue(_ instance: ChoreInstance) async throws {
        guard instance.completedAt == nil else { return }
        instance.completedAt = Date()
        instance.completedByPartnerA = iAmPartnerA
        instance.pointsAwarded = 0
        try modelContext.save()
        try await gateway.saveChoreInstance(instanceEnvelope(for: instance))
    }

    // MARK: — Nudge

    func sendNudge(for instance: ChoreInstance) async throws {
        if let last = instance.lastNudgedAt {
            var utcCal = Calendar(identifier: .gregorian)
            utcCal.timeZone = TimeZone(identifier: "UTC")!
            if utcCal.isDateInToday(last) { return }
        }
        let event = NudgeEvent(
            choreInstanceId: instance.id,
            choreTitle: instance.choreTitle,
            sentByPartnerA: iAmPartnerA
        )
        modelContext.insert(event)
        instance.lastNudgedAt = Date()
        try modelContext.save()
        try await gateway.saveNudgeEvent(nudgeEnvelope(for: event))
    }

    // MARK: — Solo backfill

    /// One-time solo→paired backfill: pushes every locally-created chore, completed
    /// instance, and points entry to the shared zone. Idempotent (CloudKit upserts).
    func soloBackfill() async -> Bool {
        var ok = true
        for chore in (try? modelContext.fetch(FetchDescriptor<Chore>())) ?? [] {
            do { try await gateway.saveChore(choreEnvelope(for: chore)) } catch { ok = false }
        }
        let instances = (try? modelContext.fetch(FetchDescriptor<ChoreInstance>())) ?? []
        for inst in instances where inst.completedAt != nil {
            do { try await gateway.saveChoreInstance(instanceEnvelope(for: inst)) } catch { ok = false }
        }
        for entry in (try? modelContext.fetch(FetchDescriptor<PointsLedgerEntry>())) ?? [] {
            do { try await gateway.savePointsEntry(pointsEnvelope(for: entry)) } catch { ok = false }
        }
        return ok
    }

    // MARK: — Zone sync

    /// Incremental-fetch token (chore deletions are soft — `isActive=false` syncs as an
    /// upsert). Also stops locally-pruned future instances resurrecting on every full fetch.
    private static let changeTokenKey = "duet.chores.changeToken"
    /// Chore IDs whose CloudKit upload failed — re-pushed on the next zone change.
    private static let pendingPushKey = "duet.chores.pendingPush"

    func handleIncomingZoneChange() async {
        await repushPendingChores()
        do {
            let token = UserDefaults.standard.data(forKey: Self.changeTokenKey)
            let changes = try await gateway.fetchChanges(since: token)
            for env in changes.chores { try upsertChore(env) }
            for env in changes.instances { try upsertChoreInstance(env) }
            for env in changes.pointsEntries { try upsertPointsEntry(env) }
            for env in changes.nudgeEvents { try upsertNudgeEvent(env) }
            try modelContext.save()
            if let newToken = changes.newToken {
                UserDefaults.standard.set(newToken, forKey: Self.changeTokenKey)
            }
            // Generate instances for any newly synced chore definitions
            try? ChoreScheduler(context: modelContext).run()
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            UserDefaults.standard.removeObject(forKey: Self.changeTokenKey)
            await handleIncomingZoneChange()
        } catch {
            logger.error("chores handleIncomingZoneChange failed: \(String(describing: error), privacy: .public)")
        }
    }

    private static func markPendingPush(_ id: UUID) {
        var ids = UserDefaults.standard.stringArray(forKey: pendingPushKey) ?? []
        if !ids.contains(id.uuidString) { ids.append(id.uuidString) }
        UserDefaults.standard.set(ids, forKey: pendingPushKey)
    }

    private static func clearPendingPush(_ id: UUID) {
        var ids = UserDefaults.standard.stringArray(forKey: pendingPushKey) ?? []
        ids.removeAll { $0 == id.uuidString }
        UserDefaults.standard.set(ids, forKey: pendingPushKey)
    }

    private func repushPendingChores() async {
        let ids = UserDefaults.standard.stringArray(forKey: Self.pendingPushKey) ?? []
        guard !ids.isEmpty else { return }
        var remaining: [String] = []
        for s in ids {
            guard let id = UUID(uuidString: s),
                  let chore = try? modelContext.fetch(
                      FetchDescriptor<Chore>(predicate: #Predicate { $0.id == id })
                  ).first else { continue }   // row gone — drop from queue
            do {
                try await gateway.saveChore(choreEnvelope(for: chore))
            } catch {
                remaining.append(s)
            }
        }
        UserDefaults.standard.set(remaining, forKey: Self.pendingPushKey)
    }

    func ensureSubscription() async {
        try? await gateway.ensureSubscription()
    }

    // MARK: — Upsert

    private func upsertChore(_ env: ChoreEnvelope) throws {
        let id = env.id
        if let existing = try modelContext.fetch(
            FetchDescriptor<Chore>(predicate: #Predicate { $0.id == id })
        ).first {
            // Cascade-delete future incomplete instances so scheduler regenerates with new definition
            if existing.isActive {
                let choreId = existing.id
                let today = Calendar.current.startOfDay(for: Date())
                let stale = (try? modelContext.fetch(FetchDescriptor<ChoreInstance>(
                    predicate: #Predicate { $0.choreId == choreId && $0.dueDate >= today && $0.completedAt == nil }
                ))) ?? []
                stale.forEach { modelContext.delete($0) }
            }
            existing.title = env.title
            existing.cadenceRaw = env.cadenceRaw
            existing.difficultyRaw = env.difficultyRaw
            existing.timeOfDayRaw = env.timeOfDayRaw
            existing.assignedToPartnerA = env.assignedToPartnerA
            existing.altStartsWithPartnerA = env.altStartsWithPartnerA
            existing.altReferenceDate = env.altReferenceDate
            existing.weekday = env.weekday
            existing.monthDay = env.monthDay
            existing.reminderMinutesSinceMidnight = env.reminderMinutesSinceMidnight
            existing.isActive = env.isActive
        } else {
            let chore = Chore(
                id: env.id,
                title: env.title,
                cadence: ChoreCadence(rawValue: env.cadenceRaw) ?? .daily,
                difficulty: ChoreDifficulty(rawValue: env.difficultyRaw) ?? .medium,
                timeOfDay: ChoreTimeOfDay(rawValue: env.timeOfDayRaw) ?? .anytime,
                assignedToPartnerA: env.assignedToPartnerA,
                altStartsWithPartnerA: env.altStartsWithPartnerA,
                altReferenceDate: env.altReferenceDate,
                weekday: env.weekday,
                monthDay: env.monthDay,
                reminderMinutesSinceMidnight: env.reminderMinutesSinceMidnight,
                createdAt: env.createdAt,
                isActive: env.isActive
            )
            modelContext.insert(chore)
        }
    }

    private func upsertChoreInstance(_ env: ChoreInstanceEnvelope) throws {
        let choreId = env.choreId
        let dueDate = env.dueDate
        guard let existing = try modelContext.fetch(
            FetchDescriptor<ChoreInstance>(
                predicate: #Predicate { $0.choreId == choreId && $0.dueDate == dueDate }
            )
        ).first else { return }  // Scheduler creates instances; we only sync completion updates

        if let at = env.completedAt, existing.completedAt == nil {
            existing.completedAt = at
            existing.completedByPartnerA = env.completedByPartnerA
            existing.pointsAwarded = env.pointsAwarded
        }
        if let n = env.lastNudgedAt, existing.lastNudgedAt == nil {
            existing.lastNudgedAt = n
        }
    }

    private func upsertPointsEntry(_ env: PointsEntryEnvelope) throws {
        let id = env.id
        let exists = !(try modelContext.fetch(
            FetchDescriptor<PointsLedgerEntry>(predicate: #Predicate { $0.id == id })
        ).isEmpty)
        guard !exists else { return }
        modelContext.insert(PointsLedgerEntry(
            id: env.id,
            earnedByPartnerA: env.earnedByPartnerA,
            points: env.points,
            choreTitle: env.choreTitle,
            choreInstanceId: env.choreInstanceId,
            isBonus: env.isBonus,
            earnedAt: env.earnedAt,
            monthKey: env.monthKey
        ))
    }

    private func upsertNudgeEvent(_ env: NudgeEventEnvelope) throws {
        let id = env.id
        let exists = !(try modelContext.fetch(
            FetchDescriptor<NudgeEvent>(predicate: #Predicate { $0.id == id })
        ).isEmpty)
        guard !exists else { return }
        // Insert with consumed=false — receiver manages their own consumed state locally
        modelContext.insert(NudgeEvent(
            id: env.id,
            choreInstanceId: env.choreInstanceId,
            choreTitle: env.choreTitle,
            sentByPartnerA: env.sentByPartnerA,
            sentAt: env.sentAt,
            consumed: false,
            isCompletion: env.isCompletion
        ))
    }

    // MARK: — Envelope helpers

    func choreEnvelope(for chore: Chore) -> ChoreEnvelope {
        ChoreEnvelope(
            id: chore.id, title: chore.title,
            cadenceRaw: chore.cadenceRaw, difficultyRaw: chore.difficultyRaw,
            timeOfDayRaw: chore.timeOfDayRaw,
            assignedToPartnerA: chore.assignedToPartnerA,
            altStartsWithPartnerA: chore.altStartsWithPartnerA,
            altReferenceDate: chore.altReferenceDate,
            weekday: chore.weekday, monthDay: chore.monthDay,
            reminderMinutesSinceMidnight: chore.reminderMinutesSinceMidnight,
            createdAt: chore.createdAt, isActive: chore.isActive
        )
    }

    private func instanceEnvelope(for i: ChoreInstance) -> ChoreInstanceEnvelope {
        ChoreInstanceEnvelope(
            choreId: i.choreId, dueDate: i.dueDate, choreTitle: i.choreTitle,
            difficultyRaw: i.difficultyRaw, timeOfDayRaw: i.timeOfDayRaw,
            assignedToPartnerA: i.assignedToPartnerA,
            completedAt: i.completedAt, completedByPartnerA: i.completedByPartnerA,
            pointsAwarded: i.pointsAwarded, lastNudgedAt: i.lastNudgedAt
        )
    }

    private func pointsEnvelope(for e: PointsLedgerEntry) -> PointsEntryEnvelope {
        PointsEntryEnvelope(
            id: e.id, earnedByPartnerA: e.earnedByPartnerA, points: e.points,
            choreTitle: e.choreTitle, choreInstanceId: e.choreInstanceId,
            isBonus: e.isBonus, earnedAt: e.earnedAt, monthKey: e.monthKey
        )
    }

    private func nudgeEnvelope(for e: NudgeEvent) -> NudgeEventEnvelope {
        NudgeEventEnvelope(
            id: e.id, choreInstanceId: e.choreInstanceId, choreTitle: e.choreTitle,
            sentByPartnerA: e.sentByPartnerA, sentAt: e.sentAt, isCompletion: e.isCompletion
        )
    }

    // MARK: — Photo compression

    private func compressed(_ photo: UIImage) -> Data {
        let scaled = photo.scaledToMaxDimension(1024)
        var lo: Double = 0.0
        var hi: Double = 0.8
        var result = scaled.jpegData(compressionQuality: hi) ?? Data()
        guard result.count > 500_000 else { return result }
        for _ in 0..<8 {
            let mid = (lo + hi) / 2
            let candidate = scaled.jpegData(compressionQuality: mid) ?? Data()
            if candidate.count <= 500_000 { lo = mid; result = candidate } else { hi = mid }
        }
        return result
    }
}

private extension UIImage {
    func scaledToMaxDimension(_ maxDim: CGFloat) -> UIImage {
        let s = size
        guard s.width > maxDim || s.height > maxDim else { return self }
        let ratio = min(maxDim / s.width, maxDim / s.height)
        let newSize = CGSize(width: s.width * ratio, height: s.height * ratio)
        return UIGraphicsImageRenderer(size: newSize).image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
