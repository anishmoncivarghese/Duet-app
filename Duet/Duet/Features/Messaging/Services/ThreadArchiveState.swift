import Foundation

/// Per-device archive state for threads, stored locally (like `ThreadReadState`).
/// Archiving is a personal organisation preference — it is NOT synced to the
/// partner, so it needs no CloudKit field and no Production schema change.
/// Just Chat (standalone) can never be archived.
enum ThreadArchiveState {
    private static let key = "com.anishvarghese.Duet.archivedThreadIDs"

    static func archivedIDs() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    static func isArchived(_ id: UUID) -> Bool {
        archivedIDs().contains(id.uuidString)
    }

    static func setArchived(_ id: UUID, _ archived: Bool) {
        var ids = archivedIDs()
        if archived { ids.insert(id.uuidString) } else { ids.remove(id.uuidString) }
        UserDefaults.standard.set(Array(ids), forKey: key)
    }
}
