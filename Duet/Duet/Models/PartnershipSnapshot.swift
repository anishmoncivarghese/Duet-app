// Duet/Duet/Duet/Models/PartnershipSnapshot.swift
import Foundation
import SwiftData

/// Persists the critical Partnership fields to UserDefaults so pairing state
/// survives a SwiftData store wipe (which can happen when a schema migration
/// fails). CloudKit will re-sync the full Partnership eventually; this snapshot
/// bridges the gap in the seconds between app launch and CloudKit delivery.
struct PartnershipSnapshot: Codable, Sendable {
    let pairingStatusRaw: String
    let myPublicKey: Data
    let partnerPublicKey: Data?
    let iAmPartnerA: Bool
    let partnerZoneOwnerName: String
    let pendingHandshakeKey: String
    let partnerADisplayName: String?
    let partnerBDisplayName: String?
    let weekStartsOnRaw: String

    static let snapshotKey = "duet.partnershipSnapshot.v1"

    // MARK: - Persistence

    static func save(_ p: Partnership) {
        guard p.pairingStatus == .active else { return }
        let snap = PartnershipSnapshot(
            pairingStatusRaw: p.pairingStatusRaw,
            myPublicKey: p.myPublicKey,
            partnerPublicKey: p.partnerPublicKey,
            iAmPartnerA: p.iAmPartnerA,
            partnerZoneOwnerName: p.partnerZoneOwnerName,
            pendingHandshakeKey: p.pendingHandshakeKey,
            partnerADisplayName: p.partnerADisplayName,
            partnerBDisplayName: p.partnerBDisplayName,
            weekStartsOnRaw: p.weekStartsOnRaw
        )
        if let data = try? JSONEncoder().encode(snap) {
            UserDefaults.standard.set(data, forKey: Self.snapshotKey)
        }
    }

    static func load() -> PartnershipSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: snapshotKey),
              let snap = try? JSONDecoder().decode(PartnershipSnapshot.self, from: data),
              snap.pairingStatusRaw == PairingStatus.active.rawValue
        else { return nil }
        return snap
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: snapshotKey)
    }

    // MARK: - Rehydration

    /// Deduplicates Partnership rows to exactly one, then rehydrates from snapshot if empty.
    ///
    /// NSPersistentCloudKitContainer + PartnershipSnapshot.insertInto() can accumulate
    /// multiple Partnership rows across wipes and re-pairs. buildMessagingCoordinator
    /// filters rows by pairingStatus == .active — with 4+ rows it never finds the right one
    /// (confirmed by console logs showing "rows=4" with no match for most of the retry window).
    ///
    /// Strategy: keep the single best row (active+keyed > active > most-recently-created),
    /// delete the rest, then rehydrate from snapshot only if the store is completely empty.
    static func deduplicateAndRehydrate(context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Partnership>())) ?? []
        guard !all.isEmpty else {
            // Store is empty — rehydrate from snapshot as a temporary bridge.
            load()?.insertInto(context: context)
            return
        }
        PairDiagLog.log("🔑PAIR dedup rows=\(all.count)")
        for row in all {
            PairDiagLog.log("🔑PAIR  row status=\(row.pairingStatusRaw) iAmA=\(row.iAmPartnerA) A=\(row.partnerADisplayName ?? "nil") B=\(row.partnerBDisplayName ?? "nil") myPub=\(!row.myPublicKey.isEmpty) partnerPub=\(row.partnerPublicKey != nil)")
        }
        // Find the best row to keep.
        let keeper = all.first { $0.pairingStatusRaw == PairingStatus.active.rawValue && !$0.myPublicKey.isEmpty && $0.partnerPublicKey != nil }
            ?? all.first { $0.pairingStatusRaw == PairingStatus.active.rawValue }
            ?? all.sorted { $0.createdAt > $1.createdAt }.first
        PairDiagLog.log("🔑PAIR dedup KEEP status=\(keeper?.pairingStatusRaw ?? "nil") iAmA=\(keeper?.iAmPartnerA.description ?? "nil") A=\(keeper?.partnerADisplayName ?? "nil") B=\(keeper?.partnerBDisplayName ?? "nil")")
        // Delete every other row.
        for row in all where row !== keeper {
            context.delete(row)
        }
        if all.count > 1 { try? context.save() }
    }

    func insertInto(context: ModelContext) {
        // Guard: never insert if a Partnership already exists (avoids duplicate rows).
        let existing = (try? context.fetch(FetchDescriptor<Partnership>())) ?? []
        guard existing.isEmpty else { return }
        let p = Partnership()
        p.pairingStatusRaw = pairingStatusRaw
        p.myPublicKey = myPublicKey
        p.partnerPublicKey = partnerPublicKey
        p.iAmPartnerA = iAmPartnerA
        p.partnerZoneOwnerName = partnerZoneOwnerName
        p.pendingHandshakeKey = pendingHandshakeKey
        p.partnerADisplayName = partnerADisplayName
        p.partnerBDisplayName = partnerBDisplayName
        p.weekStartsOnRaw = weekStartsOnRaw
        context.insert(p)
        try? context.save()
    }

    /// Internal: persist this snapshot verbatim (tests seed snapshots directly).
    func saveRaw() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.snapshotKey)
        }
    }

    /// Fills ONLY the empty/missing fields of an existing active Partnership from this
    /// snapshot — additive repair, never overwrites a value already present. Returns true
    /// if it changed anything. Used by PairingHealthService to restore partner key / zone
    /// owner / names that desynced while the row otherwise survived.
    @MainActor
    func patchMissingFields(into p: Partnership, context: ModelContext) -> Bool {
        var changed = false
        if p.myPublicKey.isEmpty && !myPublicKey.isEmpty { p.myPublicKey = myPublicKey; changed = true }
        if p.partnerPublicKey == nil, let pk = partnerPublicKey { p.partnerPublicKey = pk; changed = true }
        if p.partnerZoneOwnerName.isEmpty && !partnerZoneOwnerName.isEmpty { p.partnerZoneOwnerName = partnerZoneOwnerName; changed = true }
        if p.partnerADisplayName == nil, let n = partnerADisplayName { p.partnerADisplayName = n; changed = true }
        if p.partnerBDisplayName == nil, let n = partnerBDisplayName { p.partnerBDisplayName = n; changed = true }
        if changed { try? context.save() }
        return changed
    }
}
