// Duet/Duet/Duet/Features/Health/Services/StepCoordinator.swift
import CloudKit
import Foundation
import HealthKit
import OSLog
import SwiftData

@MainActor
@Observable
final class StepCoordinator {
    let myUserID: String
    let myDisplayName: String
    let partnerDisplayName: String
    /// From Partnership.iAmPartnerA — used to set PointsLedgerEntry.earnedByPartnerA.
    let iAmPartnerA: Bool

    private let gateway: StepGateway
    private let modelContext: ModelContext
    private var healthStore: HKHealthStore?
    /// Stored to make startObserver() idempotent — never register twice.
    private var observer: HKObserverQuery?
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "steps")

    private(set) var error: Error?

    // MARK: - Diagnostics (read-only; surfaced in PairingDiagnosticsView)
    private(set) var lastPushStatus: String = "— not yet"
    private(set) var lastFetchStatus: String = "— not yet"

    private static let diagTimeFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"; return f
    }()
    private func diagStamp() -> String { Self.diagTimeFormatter.string(from: Date()) }

    /// Read-only rows for the diagnostics screen. Shows whether the partner's entries
    /// have actually reached this phone, and the last push/fetch outcomes.
    func diagnosticRows() -> [(String, String)] {
        let all = (try? modelContext.fetch(FetchDescriptor<StepEntry>())) ?? []
        let mine = all.filter { $0.ownerUserID == myUserID }
        let partner = all.filter { $0.ownerUserID != myUserID && !$0.ownerUserID.isEmpty }
        let partnerOwner = partner.first?.ownerUserID
        return [
            ("My user ID", myUserID.isEmpty ? "EMPTY ⚠️" : "…\(myUserID.suffix(6))"),
            ("My step entries", "\(mine.count)"),
            ("Partner step entries", partner.isEmpty ? "0 ⚠️ none synced" : "\(partner.count)"),
            ("Partner owner ID", partnerOwner.map { "…\($0.suffix(6))" } ?? "—"),
            ("Last push (mine → cloud)", lastPushStatus),
            ("Last fetch (cloud → me)", lastFetchStatus),
        ]
    }

    private var changeTokenKey: String { "duet.step.changeToken.\(myUserID)" }

    init(
        modelContext: ModelContext,
        gateway: StepGateway,
        myUserID: String,
        myDisplayName: String,
        partnerDisplayName: String,
        iAmPartnerA: Bool
    ) {
        self.modelContext = modelContext
        self.gateway = gateway
        self.myUserID = myUserID
        self.myDisplayName = myDisplayName
        self.partnerDisplayName = partnerDisplayName
        self.iAmPartnerA = iAmPartnerA
    }

    // MARK: - Subscription

    func ensureSubscription() async throws {
        try await gateway.ensureSubscription()
    }

    // MARK: - Setup

    /// Creates today's StepEntry for the local user if none exists.
    /// Fetch-before-insert on (ownerUserID, startOfDay(today)).
    @discardableResult
    func setupIfNeeded() throws -> StepEntry {
        let today = Calendar.current.startOfDay(for: Date())
        if let existing = entry(ownerUserID: myUserID, day: today) { return existing }
        let e = StepEntry(
            ownerUserID: myUserID,
            date: today,
            stepCount: 0,
            stepGoal: 10_000,
            pointsAwarded: false,
            updatedAt: Date(),
            createdAt: Date()
        )
        modelContext.insert(e)
        try modelContext.save()
        // Push initial entry to zone so partner's handleIncomingZoneChange can fetch it.
        // Without this the partner shows no step data until fetchTodaySteps() runs later.
        Task { try? await gateway.saveEntry(envelope(for: e)) }
        return e
    }

    // MARK: - Fetch helpers

    func mySettings() -> StepEntry? {
        entry(ownerUserID: myUserID, day: Calendar.current.startOfDay(for: Date()))
    }

    func partnerEntry() -> StepEntry? {
        let uid = myUserID
        let today = Calendar.current.startOfDay(for: Date())
        return (try? modelContext.fetch(
            FetchDescriptor<StepEntry>(predicate: #Predicate {
                $0.ownerUserID != uid && $0.date == today
            })
        ))?.first
    }

    private func entry(ownerUserID: String, day: Date) -> StepEntry? {
        try? modelContext.fetch(
            FetchDescriptor<StepEntry>(predicate: #Predicate {
                $0.ownerUserID == ownerUserID && $0.date == day
            })
        ).first
    }

    // MARK: - Goal

    /// Saves a new goal and pushes the envelope. Never resets pointsAwarded.
    func updateGoal(_ goal: Int) async throws {
        let today = Calendar.current.startOfDay(for: Date())
        let e: StepEntry
        if let existing = entry(ownerUserID: myUserID, day: today) {
            e = existing
        } else {
            e = try setupIfNeeded()
        }
        e.stepGoal = goal
        e.updatedAt = Date()
        try modelContext.save()
        try await gateway.saveEntry(envelope(for: e))
    }

    // MARK: - Points

    /// Awards Int(stepCount / 1000) points when goal hit for the first time today.
    /// Guard: stepCount >= stepGoal && !pointsAwarded. Sets pointsAwarded = true.
    func checkAndAwardPoints() {
        let today = Calendar.current.startOfDay(for: Date())
        guard let e = entry(ownerUserID: myUserID, day: today) else { return }
        guard e.stepCount >= e.stepGoal, !e.pointsAwarded else { return }

        let ledger = PointsLedgerEntry(
            earnedByPartnerA: iAmPartnerA,
            points: Int(e.stepCount / 1000),
            choreTitle: "Steps",
            isBonus: false,
            earnedAt: Date(),
            monthKey: PointsLedgerEntry.currentMonthKey()
        )
        modelContext.insert(ledger)
        e.pointsAwarded = true
        e.updatedAt = Date()
        do {
            try modelContext.save()
        } catch {
            self.error = error
            logger.error("checkAndAwardPoints save failed: \(error, privacy: .public)")
        }
    }

    // MARK: - HealthKit

    /// Checks data availability, requests read auth for step count, enables background
    /// delivery on grant. Returns false if unavailable or denied.
    func requestHealthKitPermission() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let store = healthStore ?? HKHealthStore()
        healthStore = store
        let stepType = HKQuantityType(.stepCount)
        do {
            try await store.requestAuthorization(toShare: [], read: [stepType])
            try? await store.enableBackgroundDelivery(for: stepType, frequency: .immediate)
            return true
        } catch {
            self.error = error
            logger.error("requestHealthKitPermission failed: \(error, privacy: .public)")
            return false
        }
    }

    /// Queries HealthKit for today's cumulative step count (local calendar startOfDay).
    /// Upserts the local StepEntry and awards points if the goal is hit.
    func fetchTodaySteps() async {
        let store = healthStore ?? HKHealthStore()
        healthStore = store
        guard HKHealthStore.isHealthDataAvailable() else { return }

        let stepType = HKQuantityType(.stepCount)
        let startOfDay = Calendar.current.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(
            withStart: startOfDay, end: Date(), options: .strictStartDate
        )

        let total: Double = await withCheckedContinuation { cont in
            let query = HKStatisticsQuery(
                quantityType: stepType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, stats, _ in
                cont.resume(returning: stats?.sumQuantity()?.doubleValue(for: .count()) ?? 0)
            }
            store.execute(query)
        }

        await applyStepCount(Int(total), startOfDay: startOfDay)
    }

    /// Separated from fetchTodaySteps so the upsert logic is testable without HealthKit.
    func applyStepCount(_ count: Int, startOfDay: Date) async {
        let e: StepEntry
        if let existing = entry(ownerUserID: myUserID, day: startOfDay) {
            e = existing
        } else {
            e = StepEntry(
                ownerUserID: myUserID, date: startOfDay, stepCount: 0,
                stepGoal: 10_000, pointsAwarded: false,
                updatedAt: Date(), createdAt: Date()
            )
            modelContext.insert(e)
        }
        e.stepCount = count
        e.updatedAt = Date()
        do {
            try modelContext.save()
        } catch {
            self.error = error
            logger.error("applyStepCount save failed: \(error, privacy: .public)")
            return
        }
        checkAndAwardPoints()
        do {
            try await gateway.saveEntry(envelope(for: e))
            lastPushStatus = "✅ \(count) steps @ \(diagStamp())"
        } catch {
            lastPushStatus = "❌ \(diagStamp()): \(error.localizedDescription)"
            logger.error("step saveEntry failed: \(error, privacy: .public)")
        }
    }

    /// Idempotent. Registers an HKObserverQuery. The callback fires on a background queue
    /// and hops to MainActor before touching coordinator state.
    func startObserver() {
        guard observer == nil else { return }
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let store = healthStore ?? HKHealthStore()
        healthStore = store
        let stepType = HKQuantityType(.stepCount)
        let query = HKObserverQuery(sampleType: stepType, predicate: nil) { [weak self] _, completionHandler, _ in
            Task { @MainActor [weak self] in
                await self?.fetchTodaySteps()
            }
            completionHandler()
        }
        observer = query
        store.execute(query)
    }

    // MARK: - Care card

    func partnerCareCard() -> StepCareCard? {
        guard let p = partnerEntry(), p.stepGoal > 0 else { return nil }
        guard p.stepCount < p.stepGoal else { return nil }
        let remaining = p.stepGoal - p.stepCount
        guard remaining <= 2000 else { return nil }
        return StepCareCard(
            partnerName: partnerDisplayName,
            stepsRemaining: remaining,
            prefill: "You've got this! Almost at your step goal 💪"
        )
    }

    // MARK: - Zone change

    func handleIncomingZoneChange() async {
        let tokenData = UserDefaults.standard.data(forKey: changeTokenKey)
        do {
            let result = try await gateway.fetchChanges(since: tokenData)
            for env in result.upserted { try upsert(from: env) }
            for id in result.deletedIDs { deleteLocal(id: id) }
            if let newToken = result.newToken {
                UserDefaults.standard.set(newToken, forKey: changeTokenKey)
            }
            lastFetchStatus = "✅ \(result.upserted.count) in / \(result.deletedIDs.count) del @ \(diagStamp())"
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            // Zone was purged during re-pair — stale token. Clear it and retry from scratch.
            UserDefaults.standard.removeObject(forKey: changeTokenKey)
            await handleIncomingZoneChange()
        } catch {
            self.error = error
            lastFetchStatus = "❌ \(diagStamp()): \(error.localizedDescription)"
            logger.error("step handleIncomingZoneChange failed: \(error, privacy: .public)")
        }
    }

    // MARK: - Upsert from envelope

// MARK: - Solo backfill

    /// One-time solo→paired backfill: stamps owner IDs written before the iCloud user
    /// record name resolved, then pushes my step entries. Idempotent.
    func soloBackfill() async -> Bool {
        let entries = (try? modelContext.fetch(FetchDescriptor<StepEntry>())) ?? []
        for entry in entries where entry.ownerUserID.isEmpty { entry.ownerUserID = myUserID }
        try? modelContext.save()
        var ok = true
        for entry in entries where entry.ownerUserID == myUserID {
            do { try await gateway.saveEntry(envelope(for: entry)) } catch { ok = false }
        }
        return ok
    }

        private func upsert(from env: StepEntryEnvelope) throws {
        let day = Calendar.current.startOfDay(for: env.date)
        let owner = env.ownerUserID
        let existing = entry(ownerUserID: owner, day: day) ?? entryByID(env.id)

        let e: StepEntry
        if let found = existing {
            e = found
        } else {
            e = StepEntry(
                id: env.id, ownerUserID: owner, date: day,
                stepCount: 0, stepGoal: 10_000, pointsAwarded: false,
                updatedAt: env.updatedAt, createdAt: env.createdAt
            )
            modelContext.insert(e)
        }

        // For our own user, local HealthKit data wins if higher/newer.
        // For the partner, always take the incoming value.
        if owner == myUserID {
            if env.stepCount > e.stepCount { e.stepCount = env.stepCount }
            if env.updatedAt >= e.updatedAt {
                e.stepGoal = env.stepGoal
                e.pointsAwarded = e.pointsAwarded || env.pointsAwarded
            }
        } else {
            e.stepCount = env.stepCount
            e.stepGoal = env.stepGoal
            e.pointsAwarded = env.pointsAwarded
        }
        e.date = day
        e.ownerUserID = owner
        e.updatedAt = max(e.updatedAt, env.updatedAt)
        try modelContext.save()
    }

    private func entryByID(_ id: UUID) -> StepEntry? {
        try? modelContext.fetch(
            FetchDescriptor<StepEntry>(predicate: #Predicate { $0.id == id })
        ).first
    }

    private func deleteLocal(id: UUID) {
        if let e = entryByID(id) {
            modelContext.delete(e)
            try? modelContext.save()
        }
    }

    // MARK: - Envelope

    private func envelope(for e: StepEntry) -> StepEntryEnvelope {
        StepEntryEnvelope(
            id: e.id,
            ownerUserID: e.ownerUserID,
            date: e.date,
            stepCount: e.stepCount,
            stepGoal: e.stepGoal,
            pointsAwarded: e.pointsAwarded,
            updatedAt: e.updatedAt,
            createdAt: e.createdAt
        )
    }
}

// MARK: - StepCareCard

/// Note: CareCard/CareCardTrigger/CareAction already exist in CycleCoordinator.swift.
/// StepCareCard is a distinct type to avoid duplicate-symbol collision.
struct StepCareCard: Equatable, Sendable {
    let partnerName: String
    let stepsRemaining: Int
    let prefill: String
}
