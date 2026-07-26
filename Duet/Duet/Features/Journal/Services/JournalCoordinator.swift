// Duet/Duet/Duet/Features/Journal/Services/JournalCoordinator.swift
import CloudKit
import Foundation
import OSLog
import SwiftData

@MainActor
@Observable
final class JournalCoordinator {
    private let modelContext: ModelContext
    private let gateway: JournalGateway
    let cryptoSession: MessageCryptoSession
    let myUserID: String
    let myDisplayName: String
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "journal")
    private static let timeSeparatorFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateFormat = "h:mm a"
        return fmt
    }()

    private(set) var decryptedBodies: [UUID: String] = [:]
    private(set) var isLoading = false
    private(set) var error: Error?

    private var changeTokenKey: String { "duet.journal.changeToken.\(myUserID)" }

    init(
        modelContext: ModelContext,
        gateway: JournalGateway,
        cryptoSession: MessageCryptoSession,
        myUserID: String,
        myDisplayName: String
    ) {
        self.modelContext = modelContext
        self.gateway = gateway
        self.cryptoSession = cryptoSession
        self.myUserID = myUserID
        self.myDisplayName = myDisplayName
    }

    // MARK: - Public API

    func ensureSubscription() async throws {
        try await gateway.ensureSubscription()
    }

    func createOrOpenEntry(for date: Date) throws -> JournalEntry {
        let startOfDay = Calendar.current.startOfDay(for: date)
        let uid = myUserID
        let existing = try modelContext.fetch(
            FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.authorUserID == uid && $0.entryDate == startOfDay })
        )
        if let entry = existing.first {
            if decryptedBodies[entry.id] == nil {
                decryptedBodies[entry.id] = (try? decryptBody(of: entry)) ?? ""
            }
            return entry
        }
        let entry = JournalEntry()
        entry.authorUserID = myUserID
        entry.authorName = myDisplayName
        entry.entryDate = startOfDay
        entry.createdAt = Date()
        entry.lastEditedAt = Date()
        entry.lastAppendedAt = Date()
        modelContext.insert(entry)
        try modelContext.save()
        decryptedBodies[entry.id] = ""
        return entry
    }

    func appendText(_ text: String, to entry: JournalEntry) async throws {
        guard !text.isEmpty else { return }
        // Populate cache from disk if missing (guards against data loss after clearCache)
        if decryptedBodies[entry.id] == nil {
            decryptedBodies[entry.id] = (try? decryptBody(of: entry)) ?? ""
        }
        var current = decryptedBodies[entry.id] ?? ""
        let needsSeparator = !current.isEmpty && Date().timeIntervalSince(entry.lastAppendedAt) > 7200
        if needsSeparator {
            current += "\n— \(Self.timeSeparatorFormatter.string(from: Date())) —\n"
        }
        current += text
        let (ciphertext, nonce) = try cryptoSession.seal(Data(current.utf8))
        entry.bodyCiphertext = ciphertext
        entry.bodyNonce = nonce
        entry.lastAppendedAt = Date()
        entry.lastEditedAt = Date()
        try modelContext.save()
        decryptedBodies[entry.id] = current
        try await gateway.saveEntry(envelope(for: entry))
        do { try checkAndAwardJournalStreak(for: entry.entryDate) }
        catch { logger.error("journal streak award failed: \(error, privacy: .public)") }
    }

    func setMood(_ mood: Mood?, on entry: JournalEntry) async throws {
        entry.moodRaw = mood?.rawValue ?? ""
        entry.lastEditedAt = Date()
        // lastAppendedAt NOT updated — must not reset the separator gap clock
        try modelContext.save()
        try await gateway.saveEntry(envelope(for: entry))
        do { try checkAndAwardJournalStreak(for: entry.entryDate) }
        catch { logger.error("journal streak award failed: \(error, privacy: .public)") }
    }

    func fetchEntries(for date: Date) throws -> [JournalEntry] {
        let startOfDay = Calendar.current.startOfDay(for: date)
        return try modelContext.fetch(
            FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.entryDate == startOfDay })
        )
    }

    func decryptedBody(for entry: JournalEntry) -> String {
        if let cached = decryptedBodies[entry.id] { return cached }
        // Cache miss — decrypt from stored ciphertext (e.g. after app restart)
        let decrypted = (try? decryptBody(of: entry)) ?? ""
        decryptedBodies[entry.id] = decrypted
        return decrypted
    }

    func updateDecryptedBodyCache(for entry: JournalEntry, body: String) {
        decryptedBodies[entry.id] = body
    }

    func saveFullBody(_ text: String, to entry: JournalEntry) async throws {
        guard !text.isEmpty else { return }
        let (ciphertext, nonce) = try cryptoSession.seal(Data(text.utf8))
        entry.bodyCiphertext = ciphertext
        entry.bodyNonce = nonce
        entry.lastEditedAt = Date()
        entry.lastAppendedAt = Date()
        try modelContext.save()
        decryptedBodies[entry.id] = text
        try await gateway.saveEntry(envelope(for: entry))
        do { try checkAndAwardJournalStreak(for: entry.entryDate) }
        catch { logger.error("journal streak award failed: \(error, privacy: .public)") }
    }

    func datesWithEntries() throws -> Set<Date> {
        let all = try modelContext.fetch(FetchDescriptor<JournalEntry>())
        return Set(all.map { Calendar.current.startOfDay(for: $0.entryDate) })
    }

    func onThisDayEntry(for date: Date) throws -> JournalEntry? {
        guard let oneYearAgo = Calendar.current.date(byAdding: .year, value: -1, to: date) else { return nil }
        let target = Calendar.current.startOfDay(for: oneYearAgo)
        let uid = myUserID
        return try modelContext.fetch(
            FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.authorUserID == uid && $0.entryDate == target })
        ).first
    }

    func handleIncomingZoneChange() async {
        let tokenData = UserDefaults.standard.data(forKey: changeTokenKey)
        do {
            let result = try await gateway.fetchChanges(since: tokenData)
            for env in result.upserted { try upsertEntry(from: env) }
            for id in result.deletedIDs { deleteLocalEntry(id: id) }
            if let newToken = result.newToken {
                UserDefaults.standard.set(newToken, forKey: changeTokenKey)
            }
            try checkAndAwardJournalStreak(for: Calendar.current.startOfDay(for: Date()))
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            UserDefaults.standard.removeObject(forKey: changeTokenKey)
            await handleIncomingZoneChange()
        } catch {
            self.error = error
            logger.error("journal handleIncomingZoneChange failed: \(error, privacy: .public)")
        }
    }

    func clearCache() {
        decryptedBodies.removeAll()
    }

    // MARK: - Private helpers

    private func decryptBody(of entry: JournalEntry) throws -> String {
        guard !entry.bodyCiphertext.isEmpty else { return "" }
        let data = try cryptoSession.open(ciphertext: entry.bodyCiphertext, nonce: entry.bodyNonce)
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func upsertEntry(from env: JournalEntryEnvelope) throws {
        let id = env.id
        let existing = try modelContext.fetch(
            FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.id == id })
        )
        let entry: JournalEntry
        if let e = existing.first {
            entry = e
        } else {
            entry = JournalEntry()
            entry.id = env.id
            modelContext.insert(entry)
        }
        entry.authorUserID   = env.authorUserID
        entry.authorName     = env.authorName
        entry.entryDate      = env.entryDate
        entry.createdAt      = env.createdAt
        entry.lastEditedAt   = env.lastEditedAt
        entry.lastAppendedAt = env.lastAppendedAt
        entry.moodRaw        = env.moodRaw
        entry.bodyCiphertext = env.bodyCiphertext
        entry.bodyNonce      = env.bodyNonce
        try modelContext.save()
        if !env.bodyCiphertext.isEmpty,
           let data = try? cryptoSession.open(ciphertext: env.bodyCiphertext, nonce: env.bodyNonce),
           let text = String(data: data, encoding: .utf8) {
            decryptedBodies[env.id] = text
        } else {
            decryptedBodies[env.id] = ""
        }
    }

    private func deleteLocalEntry(id: UUID) {
        if let entry = try? modelContext.fetch(
            FetchDescriptor<JournalEntry>(predicate: #Predicate { $0.id == id })
        ).first {
            modelContext.delete(entry)
            decryptedBodies.removeValue(forKey: id)
            try? modelContext.save()
        }
    }

    private func checkAndAwardJournalStreak(for date: Date) throws {
        let entries = try fetchEntries(for: date)
        let authorIDs = Set(entries.map(\.authorUserID))
        guard authorIDs.count >= 2 else { return }
        let startOfDay = Calendar.current.startOfDay(for: date)
        guard let endOfDay = Calendar.current.date(byAdding: .day, value: 1, to: startOfDay) else { return }
        let existing = try modelContext.fetch(
            FetchDescriptor<PointsLedgerEntry>(predicate: #Predicate {
                $0.choreTitle == "Journal streak" && $0.earnedAt >= startOfDay && $0.earnedAt < endOfDay
            })
        )
        guard existing.isEmpty else { return }
        let monthKey = PointsLedgerEntry.currentMonthKey()
        let now = Date()
        modelContext.insert(PointsLedgerEntry(earnedByPartnerA: true,  points: 5, choreTitle: "Journal streak", isBonus: true, earnedAt: now, monthKey: monthKey))
        modelContext.insert(PointsLedgerEntry(earnedByPartnerA: false, points: 5, choreTitle: "Journal streak", isBonus: true, earnedAt: now, monthKey: monthKey))
        try modelContext.save()
    }

    private func envelope(for entry: JournalEntry) -> JournalEntryEnvelope {
        JournalEntryEnvelope(
            id: entry.id,
            authorUserID: entry.authorUserID,
            authorName: entry.authorName,
            entryDate: entry.entryDate,
            createdAt: entry.createdAt,
            lastEditedAt: entry.lastEditedAt,
            lastAppendedAt: entry.lastAppendedAt,
            moodRaw: entry.moodRaw,
            bodyCiphertext: entry.bodyCiphertext,
            bodyNonce: entry.bodyNonce
        )
    }

    // MARK: - Solo backfill

    /// One-time solo→paired backfill: stamps author IDs written before the iCloud user
    /// record name resolved, re-encrypts solo-key entries with the couple's shared key,
    /// then pushes my entries to the shared zone. Idempotent.
    func soloBackfill(soloSession: MessageCryptoSession?) async -> Bool {
        let rows = (try? modelContext.fetch(FetchDescriptor<JournalEntry>())) ?? []
        for entry in rows {
            if entry.authorUserID.isEmpty { entry.authorUserID = myUserID }
            guard entry.authorUserID == myUserID, !entry.bodyCiphertext.isEmpty else { continue }
            if (try? cryptoSession.open(ciphertext: entry.bodyCiphertext, nonce: entry.bodyNonce)) == nil,
               let solo = soloSession,
               let plain = try? solo.open(ciphertext: entry.bodyCiphertext, nonce: entry.bodyNonce),
               let sealed = try? cryptoSession.seal(plain) {
                entry.bodyCiphertext = sealed.ciphertext
                entry.bodyNonce = sealed.nonce
            }
        }
        try? modelContext.save()
        var ok = true
        for entry in rows where entry.authorUserID == myUserID {
            do { try await gateway.saveEntry(envelope(for: entry)) } catch { ok = false }
        }
        return ok
    }
}
