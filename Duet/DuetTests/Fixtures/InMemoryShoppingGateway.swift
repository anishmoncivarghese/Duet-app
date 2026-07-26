// Duet/Duet/DuetTests/Fixtures/InMemoryShoppingGateway.swift
@testable import Duet
import Foundation

actor InMemoryShoppingGateway: ShoppingGateway {
    private(set) var lists: [UUID: ShoppingListEnvelope] = [:]
    private(set) var items: [UUID: ShoppingItemEnvelope] = [:]
    private(set) var deletedListIDs: [UUID] = []
    private(set) var deletedItemIDs: [UUID] = []
    private(set) var subscriptionEnsured = false

    var saveListError: Error?
    var saveItemError: Error?
    var fetchChangesError: Error?

    func saveList(_ env: ShoppingListEnvelope) async throws {
        if let e = saveListError { saveListError = nil; throw e }
        lists[env.id] = env
    }

    func saveItem(_ env: ShoppingItemEnvelope) async throws {
        if let e = saveItemError { saveItemError = nil; throw e }
        items[env.id] = env
    }

    func deleteList(id: UUID) async throws {
        lists.removeValue(forKey: id)
        deletedListIDs.append(id)
    }

    func deleteItem(id: UUID) async throws {
        items.removeValue(forKey: id)
        deletedItemIDs.append(id)
    }

    func fetchChanges(since: Data?) async throws -> ShoppingZoneChanges {
        if let e = fetchChangesError { fetchChangesError = nil; throw e }
        return ShoppingZoneChanges(
            upsertedLists: Array(lists.values),
            upsertedItems: Array(items.values),
            deletedListIDs: [],
            deletedItemIDs: [],
            newToken: nil
        )
    }

    func ensureSubscription() async throws {
        subscriptionEnsured = true
    }

    // MARK: - Seed helpers

    func seedList(_ env: ShoppingListEnvelope) { lists[env.id] = env }
    func seedItem(_ env: ShoppingItemEnvelope) { items[env.id] = env }
}
