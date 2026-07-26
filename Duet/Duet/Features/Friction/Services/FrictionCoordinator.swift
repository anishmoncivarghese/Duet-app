// Duet/Duet/Duet/Features/Friction/Services/FrictionCoordinator.swift
import CloudKit
import Foundation
import OSLog
import SwiftData

enum FrictionError: Error, Equatable { case emptyTitle }

@MainActor
@Observable
final class FrictionCoordinator {
    private let modelContext: ModelContext
    private let gateway: FrictionGateway
    let myUserID: String
    let partnerDisplayName: String
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "friction")

    private(set) var error: Error?
    private var changeTokenKey: String { "duet.friction.changeToken.\(myUserID)" }

    init(modelContext: ModelContext, gateway: FrictionGateway, myUserID: String, partnerDisplayName: String) {
        self.modelContext = modelContext
        self.gateway = gateway
        self.myUserID = myUserID
        self.partnerDisplayName = partnerDisplayName
    }

    func ensureSubscription() async throws { try await gateway.ensureSubscription() }

    // MARK: - Mutations

    func createConflict(title: String, topic: ConflictTopic, severity: ConflictSeverity,
                        trigger: ConflictTrigger?, myText: String) async throws -> Conflict {
        // Defense-in-depth: never create a titleless "ghost" conflict (the editor already
        // disables Save on an empty title, but a blank one must never reach the store/CloudKit).
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { throw FrictionError.emptyTitle }
        let c = Conflict()
        c.title = cleanTitle
        c.topicRaw = topic.rawValue
        c.severityRaw = severity.rawValue
        c.triggerRaw = trigger?.rawValue
        c.statusRaw = ConflictStatus.open.rawValue
        c.p1AuthorID = myUserID
        c.p1Text = myText
        modelContext.insert(c)
        try modelContext.save()
        try await gateway.saveConflict(envelope(for: c), myUserID: myUserID, resolving: false)
        return c
    }

    /// Fills whichever slot belongs to this device. Slot 1 is the initiator's;
    /// anyone who is not the slot-1 author writes slot 2.
    func addMyPerspective(text: String, mood: ConflictMood?, to c: Conflict) async throws {
        if c.p1AuthorID == myUserID {
            c.p1Text = text
            c.p1MoodRaw = mood?.rawValue
        } else {
            c.p2AuthorID = myUserID
            c.p2Text = text
            c.p2MoodRaw = mood?.rawValue
        }
        try modelContext.save()
        try await gateway.saveConflict(envelope(for: c), myUserID: myUserID, resolving: false)
    }

    func resolve(_ c: Conflict, myMood: ConflictMood?) async throws {
        c.statusRaw = ConflictStatus.resolved.rawValue
        c.resolvedAt = Date()
        c.resolvedByID = myUserID
        if let mood = myMood {
            if c.p1AuthorID == myUserID { c.p1MoodRaw = mood.rawValue }
            else if c.p2AuthorID == myUserID { c.p2MoodRaw = mood.rawValue }
        }
        try modelContext.save()
        try await gateway.saveConflict(envelope(for: c), myUserID: myUserID, resolving: true)
    }

    func reopen(_ c: Conflict) async throws {
        c.statusRaw = ConflictStatus.open.rawValue
        c.resolvedAt = nil
        c.resolvedByID = nil
        try modelContext.save()
        try await gateway.saveConflict(envelope(for: c), myUserID: myUserID, resolving: true)
    }

    /// Detects blank-title "ghost" conflicts and logs them WITHOUT deleting. The CloudKit
    /// mirror imports gateway records as ghost rows and links the pair; deleting the local
    /// ghost can delete the REAL record from CloudKit for both partners (issues.md
    /// 2026-07-03). Ghosts are excluded from all query surfaces instead.
    func logGhostConflicts() {
        let all = (try? modelContext.fetch(FetchDescriptor<Conflict>())) ?? []
        let ghosts = all.filter { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !ghosts.isEmpty else { return }
        logger.info("💥FRIC ghosts present (hidden, NOT deleted): \(ghosts.count)")
    }

    // MARK: - Queries

    func conflicts(resolved: Bool) throws -> [Conflict] {
        let target = (resolved ? ConflictStatus.resolved : ConflictStatus.open).rawValue
        var d = FetchDescriptor<Conflict>(predicate: #Predicate { $0.statusRaw == target })
        d.sortBy = [SortDescriptor(\.occurredOn, order: .reverse)]
        // Ghost rows (blank title) are kept in the store but never surfaced (spec Fix B).
        return try modelContext.fetch(d)
            .filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    func allConflicts() throws -> [Conflict] {
        var d = FetchDescriptor<Conflict>()
        d.sortBy = [SortDescriptor(\.occurredOn, order: .reverse)]
        return try modelContext.fetch(d)
            .filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    func openCount() throws -> Int {
        let open = ConflictStatus.open.rawValue
        return try modelContext.fetchCount(FetchDescriptor<Conflict>(predicate: #Predicate { $0.statusRaw == open }))
    }

    // MARK: - Display helpers

    func myText(in c: Conflict) -> String { c.p1AuthorID == myUserID ? c.p1Text : (c.p2Text ?? "") }
    func partnerText(in c: Conflict) -> String { c.p1AuthorID == myUserID ? (c.p2Text ?? "") : c.p1Text }
    func iHaveWrittenMySide(_ c: Conflict) -> Bool {
        c.p1AuthorID == myUserID ? !c.p1Text.isEmpty : !(c.p2Text ?? "").isEmpty
    }

    // MARK: - Insights

    func insights() throws -> FrictionInsightsData {
        FrictionInsights.compute(from: try allConflicts().map(envelope(for:)))
    }

    // MARK: - Sync

    func handleIncomingZoneChange() async {
        let tokenData = UserDefaults.standard.data(forKey: changeTokenKey)
        do {
            let result = try await gateway.fetchChanges(since: tokenData)
            for env in result.upserted {
                let before = snapshot(id: env.id)
                try upsert(from: env)
                FrictionNotificationService.handle(
                    env: env,
                    previouslyExisted: before.existed,
                    previouslyHadPartnerSide: before.p2Filled,
                    previouslyResolved: before.resolved,
                    myUserID: myUserID,
                    partnerName: partnerDisplayName)
            }
            for id in result.deletedIDs { deleteLocal(id: id) }
            if let newToken = result.newToken {
                UserDefaults.standard.set(newToken, forKey: changeTokenKey)
            }
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            UserDefaults.standard.removeObject(forKey: changeTokenKey)
            await handleIncomingZoneChange()
        } catch {
            self.error = error
            logger.error("friction handleIncomingZoneChange failed: \(error, privacy: .public)")
        }
    }

    // MARK: - Private

    private struct Snapshot { let existed: Bool; let p2Filled: Bool; let resolved: Bool }

    private func snapshot(id: UUID) -> Snapshot {
        guard let c = try? modelContext.fetch(FetchDescriptor<Conflict>(predicate: #Predicate { $0.id == id })).first
        else { return Snapshot(existed: false, p2Filled: false, resolved: false) }
        return Snapshot(existed: true, p2Filled: !(c.p2Text ?? "").isEmpty, resolved: c.isResolved)
    }

// MARK: — Solo backfill

    /// One-time solo→paired backfill: pushes every locally-created conflict. Idempotent.
    func soloBackfill() async -> Bool {
        var ok = true
        for conflict in (try? modelContext.fetch(FetchDescriptor<Conflict>())) ?? [] {
            do { try await gateway.saveConflict(envelope(for: conflict), myUserID: myUserID, resolving: false) } catch { ok = false }
        }
        return ok
    }

    private func upsert(from env: ConflictEnvelope) throws {
        let id = env.id
        let existing = try modelContext.fetch(FetchDescriptor<Conflict>(predicate: #Predicate { $0.id == id })).first
        let c = existing ?? Conflict()
        if existing == nil { c.id = env.id; modelContext.insert(c) }
        c.createdAt = env.createdAt
        c.occurredOn = env.occurredOn
        c.title = env.title
        c.topicRaw = env.topicRaw
        c.severityRaw = env.severityRaw
        c.triggerRaw = env.triggerRaw
        c.statusRaw = env.statusRaw
        c.resolvedAt = env.resolvedAt
        c.resolvedByID = env.resolvedByID
        c.p1AuthorID = env.p1AuthorID
        c.p1Text = env.p1Text
        c.p1MoodRaw = env.p1MoodRaw
        c.p2AuthorID = env.p2AuthorID
        c.p2Text = env.p2Text
        c.p2MoodRaw = env.p2MoodRaw
        try modelContext.save()
    }

    private func deleteLocal(id: UUID) {
        if let c = try? modelContext.fetch(FetchDescriptor<Conflict>(predicate: #Predicate { $0.id == id })).first {
            modelContext.delete(c)
            try? modelContext.save()
        }
    }

    private func envelope(for c: Conflict) -> ConflictEnvelope {
        ConflictEnvelope(
            id: c.id, createdAt: c.createdAt, occurredOn: c.occurredOn, title: c.title,
            topicRaw: c.topicRaw, severityRaw: c.severityRaw, triggerRaw: c.triggerRaw,
            statusRaw: c.statusRaw, resolvedAt: c.resolvedAt, resolvedByID: c.resolvedByID,
            p1AuthorID: c.p1AuthorID, p1Text: c.p1Text, p1MoodRaw: c.p1MoodRaw,
            p2AuthorID: c.p2AuthorID, p2Text: c.p2Text, p2MoodRaw: c.p2MoodRaw)
    }
}
