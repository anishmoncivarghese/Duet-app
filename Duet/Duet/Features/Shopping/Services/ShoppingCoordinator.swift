// Duet/Duet/Duet/Features/Shopping/Services/ShoppingCoordinator.swift
import CloudKit
import Foundation
import OSLog
import SwiftData

@MainActor
@Observable
final class ShoppingCoordinator {
    private let modelContext: ModelContext
    private let gateway: ShoppingGateway
    private let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "shopping")

    init(modelContext: ModelContext, gateway: ShoppingGateway) {
        self.modelContext = modelContext
        self.gateway = gateway
    }

    // MARK: - List operations

    func createList(name: String, byUserID: String, byName: String) async throws {
        let existing = try modelContext.fetch(
            FetchDescriptor<ShoppingList>(predicate: #Predicate { $0.statusRaw == "active" })
        )
        guard existing.isEmpty else { throw ShoppingCoordinatorError.activeListAlreadyExists }
        let list = ShoppingList()
        list.name = name
        list.createdByUserID = byUserID
        list.createdByName = byName
        modelContext.insert(list)
        try modelContext.save()
        try await gateway.saveList(listEnvelope(for: list))
    }

    func renameList(_ list: ShoppingList, name: String) async throws {
        list.name = name
        try modelContext.save()
        try await gateway.saveList(listEnvelope(for: list))
    }

    func archiveList(_ list: ShoppingList) async throws {
        list.statusRaw = "archived"
        list.archivedAt = Date()
        try modelContext.save()
        try await gateway.saveList(listEnvelope(for: list))
    }

    func reopenList(_ list: ShoppingList) async throws {
        let listID = list.id
        let items = try modelContext.fetch(
            FetchDescriptor<ShoppingItem>(predicate: #Predicate { $0.listID == listID })
        )
        for item in items {
            item.checkedAt = nil
            item.checkedByUserID = nil
            item.checkedByName = nil
        }
        list.statusRaw = "active"
        list.archivedAt = nil
        try modelContext.save()
        do { try await gateway.saveList(listEnvelope(for: list)) } catch {
            logger.error("shopping reopenList saveList failed: \(error, privacy: .public)")
        }
        for item in items {
            do { try await gateway.saveItem(itemEnvelope(for: item)) } catch {
                logger.error("shopping reopenList saveItem failed: \(error, privacy: .public)")
            }
        }
    }

    // MARK: - Item operations

    func addItem(to list: ShoppingList, name: String, quantity: String, category: ShoppingCategory = .other, byUserID: String, byName: String) async throws {
        let listID = list.id
        let existing = try modelContext.fetch(
            FetchDescriptor<ShoppingItem>(predicate: #Predicate { $0.listID == listID })
        )
        let nextOrder = (existing.map(\.sortOrder).max() ?? -1) + 1
        let item = ShoppingItem()
        item.listID = list.id
        item.name = name
        item.quantity = quantity
        item.categoryRaw = category.rawValue
        item.sortOrder = nextOrder
        item.addedByUserID = byUserID
        item.addedByName = byName
        modelContext.insert(item)
        try modelContext.save()
        try await gateway.saveItem(itemEnvelope(for: item))
    }

    func checkItem(_ item: ShoppingItem, by userID: String, byName: String) async throws {
        item.checkedAt = Date()
        item.checkedByUserID = userID
        item.checkedByName = byName
        try modelContext.save()
        try await gateway.saveItem(itemEnvelope(for: item))
        // No auto-archive: a fully-ticked list stays in Active (user decision 2026-06-12) —
        // the detail view offers an explicit "Archive list" button once everything is checked.
    }

    func uncheckItem(_ item: ShoppingItem) async throws {
        item.checkedAt = nil
        item.checkedByUserID = nil
        item.checkedByName = nil
        try modelContext.save()
        try await gateway.saveItem(itemEnvelope(for: item))
    }

    func deleteItem(_ item: ShoppingItem) async throws {
        let id = item.id
        modelContext.delete(item)
        try modelContext.save()
        try await gateway.deleteItem(id: id)
    }

    func deleteArchivedList(_ list: ShoppingList) async throws {
        let listID = list.id
        let items = try modelContext.fetch(
            FetchDescriptor<ShoppingItem>(predicate: #Predicate { $0.listID == listID })
        )
        for item in items {
            let itemID = item.id
            modelContext.delete(item)
            try await gateway.deleteItem(id: itemID)
        }
        modelContext.delete(list)
        try modelContext.save()
        try await gateway.deleteList(id: listID)
    }

    // MARK: - Sync

    func handleIncomingZoneChange() async {
        do {
            let token = UserDefaults.standard.data(forKey: Self.changeTokenKey)
            let changes = try await gateway.fetchChanges(since: token)
            for env in changes.upsertedLists { try upsertList(env) }
            for env in changes.upsertedItems { try upsertItem(env) }
            for id in changes.deletedItemIDs { try deleteLocalItem(id: id) }
            for id in changes.deletedListIDs { try deleteLocalList(id: id) }
            try modelContext.save()
            if let newToken = changes.newToken {
                UserDefaults.standard.set(newToken, forKey: Self.changeTokenKey)
            }
        } catch let ck as CKError where ck.code == .changeTokenExpired {
            UserDefaults.standard.removeObject(forKey: Self.changeTokenKey)
            await handleIncomingZoneChange()
        } catch {
            logger.error("shopping handleIncomingZoneChange failed: \(error, privacy: .public)")
        }
    }

    /// Incremental-fetch token — without it partner deletions never propagate.
    private static let changeTokenKey = "duet.shopping.changeToken"

    func ensureSubscription() async {
        try? await gateway.ensureSubscription()
    }

    // MARK: - Private helpers

    private func upsertList(_ env: ShoppingListEnvelope) throws {
        let id = env.id
        if let existing = try modelContext.fetch(
            FetchDescriptor<ShoppingList>(predicate: #Predicate { $0.id == id })
        ).first {
            // Update existing — skip active-conflict check since this list already exists
            existing.name = env.name
            existing.archivedAt = env.archivedAt
            existing.statusRaw = env.statusRaw
            existing.createdByUserID = env.createdByUserID
            existing.createdByName = env.createdByName
        } else {
            // Active-list conflict (e.g. two solo users pairing, each with an active
            // list): keep OURS active, import THEIRS as archived — visible and
            // recoverable instead of silently never appearing.
            var incomingStatus = env.statusRaw
            var incomingArchivedAt = env.archivedAt
            if env.statusRaw == "active" {
                let activeCount = (try? modelContext.fetch(
                    FetchDescriptor<ShoppingList>(predicate: #Predicate { $0.statusRaw == "active" })
                ).count) ?? 0
                if activeCount > 0 {
                    logger.warning("shopping: importing incoming active list \(id) as archived — local active list exists")
                    incomingStatus = "archived"
                    incomingArchivedAt = env.archivedAt ?? Date()
                }
            }
            let list = ShoppingList()
            list.id = env.id
            list.name = env.name
            list.createdAt = env.createdAt
            list.archivedAt = incomingArchivedAt
            list.statusRaw = incomingStatus
            list.createdByUserID = env.createdByUserID
            list.createdByName = env.createdByName
            modelContext.insert(list)
        }
    }

    private func upsertItem(_ env: ShoppingItemEnvelope) throws {
        // Orphan guard: skip if parent list doesn't exist
        let listID = env.listID
        guard (try? modelContext.fetch(
            FetchDescriptor<ShoppingList>(predicate: #Predicate { $0.id == listID })
        ).first) != nil else {
            logger.warning("shopping: skipping orphan item \(env.id) — listID \(listID) not found")
            return
        }
        let id = env.id
        if let existing = try modelContext.fetch(
            FetchDescriptor<ShoppingItem>(predicate: #Predicate { $0.id == id })
        ).first {
            existing.name = env.name
            existing.quantity = env.quantity
            existing.sortOrder = env.sortOrder
            existing.addedByUserID = env.addedByUserID
            existing.addedByName = env.addedByName
            existing.checkedAt = env.checkedAt
            existing.checkedByUserID = env.checkedByUserID
            existing.checkedByName = env.checkedByName
        } else {
            let item = ShoppingItem()
            item.id = env.id
            item.listID = env.listID
            item.name = env.name
            item.quantity = env.quantity
            item.sortOrder = env.sortOrder
            item.addedByUserID = env.addedByUserID
            item.addedByName = env.addedByName
            item.checkedAt = env.checkedAt
            item.checkedByUserID = env.checkedByUserID
            item.checkedByName = env.checkedByName
            modelContext.insert(item)
        }
    }

    private func deleteLocalItem(id: UUID) throws {
        guard let item = try modelContext.fetch(
            FetchDescriptor<ShoppingItem>(predicate: #Predicate { $0.id == id })
        ).first else { return }
        modelContext.delete(item)
    }

    private func deleteLocalList(id: UUID) throws {
        let listID = id
        let items = (try? modelContext.fetch(
            FetchDescriptor<ShoppingItem>(predicate: #Predicate { $0.listID == listID })
        )) ?? []
        for item in items { modelContext.delete(item) }
        guard let list = try modelContext.fetch(
            FetchDescriptor<ShoppingList>(predicate: #Predicate { $0.id == id })
        ).first else { return }
        modelContext.delete(list)
    }

    private func listEnvelope(for list: ShoppingList) -> ShoppingListEnvelope {
        ShoppingListEnvelope(
            id: list.id, name: list.name, createdAt: list.createdAt,
            archivedAt: list.archivedAt, statusRaw: list.statusRaw,
            createdByUserID: list.createdByUserID, createdByName: list.createdByName
        )
    }

    private func itemEnvelope(for item: ShoppingItem) -> ShoppingItemEnvelope {
        ShoppingItemEnvelope(
            id: item.id, listID: item.listID, name: item.name, quantity: item.quantity,
            categoryRaw: item.categoryRaw,
            sortOrder: item.sortOrder, addedByUserID: item.addedByUserID, addedByName: item.addedByName,
            checkedAt: item.checkedAt, checkedByUserID: item.checkedByUserID, checkedByName: item.checkedByName
        )
    }

    // MARK: - Solo backfill

    /// One-time solo→paired backfill: pushes every locally-created list + item. Idempotent.
    func soloBackfill() async -> Bool {
        var ok = true
        for list in (try? modelContext.fetch(FetchDescriptor<ShoppingList>())) ?? [] {
            do { try await gateway.saveList(listEnvelope(for: list)) } catch { ok = false }
        }
        for item in (try? modelContext.fetch(FetchDescriptor<ShoppingItem>())) ?? [] {
            do { try await gateway.saveItem(itemEnvelope(for: item)) } catch { ok = false }
        }
        return ok
    }
}
