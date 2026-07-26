// Duet/Duet/DuetTests/Shopping/ShoppingCoordinatorTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct ShoppingCoordinatorTests {

    private func makeCoordinator() throws -> (ShoppingCoordinator, ModelContext, InMemoryShoppingGateway) {
        let config = ModelConfiguration(
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(
            for: ShoppingList.self, ShoppingItem.self,
            configurations: config
        )
        let ctx = container.mainContext
        let gateway = InMemoryShoppingGateway()
        let coord = ShoppingCoordinator(modelContext: ctx, gateway: gateway)
        return (coord, ctx, gateway)
    }

    private func makeListEnvelope(
        id: UUID = UUID(),
        statusRaw: String = "active"
    ) -> ShoppingListEnvelope {
        ShoppingListEnvelope(
            id: id, name: "Test List", createdAt: Date(),
            archivedAt: nil, statusRaw: statusRaw,
            createdByUserID: "_alice", createdByName: "Alice"
        )
    }

    private func makeItemEnvelope(
        id: UUID = UUID(),
        listID: UUID,
        sortOrder: Int = 0
    ) -> ShoppingItemEnvelope {
        ShoppingItemEnvelope(
            id: id, listID: listID, name: "Milk", quantity: "2L",
            categoryRaw: ShoppingCategory.other.rawValue,
            sortOrder: sortOrder, addedByUserID: "_alice", addedByName: "Alice",
            checkedAt: nil, checkedByUserID: nil, checkedByName: nil
        )
    }

    // MARK: - createList

    @Test func createListInsertsIntoSwiftData() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.createList(name: "Weekly Groceries", byUserID: "_alice", byName: "Alice")
        let lists = try ctx.fetch(FetchDescriptor<ShoppingList>())
        #expect(lists.count == 1)
        #expect(lists.first?.name == "Weekly Groceries")
        #expect(lists.first?.statusRaw == "active")
    }

    @Test func createListCallsGateway() async throws {
        let (coord, _, gateway) = try makeCoordinator()
        try await coord.createList(name: "Groceries", byUserID: "_alice", byName: "Alice")
        let saved = await gateway.lists
        #expect(saved.count == 1)
        #expect(saved.values.first?.name == "Groceries")
    }

    @Test func createListThrowsIfActiveListExists() async throws {
        let (coord, _, _) = try makeCoordinator()
        try await coord.createList(name: "List 1", byUserID: "_alice", byName: "Alice")
        await #expect(throws: ShoppingCoordinatorError.activeListAlreadyExists) {
            try await coord.createList(name: "List 2", byUserID: "_alice", byName: "Alice")
        }
    }

    // MARK: - addItem

    @Test func addItemInsertsWithCorrectListID() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.createList(name: "Groceries", byUserID: "_alice", byName: "Alice")
        let list = try #require(try ctx.fetch(FetchDescriptor<ShoppingList>()).first)
        try await coord.addItem(to: list, name: "Milk", quantity: "2L", byUserID: "_alice", byName: "Alice")
        let items = try ctx.fetch(FetchDescriptor<ShoppingItem>())
        #expect(items.count == 1)
        #expect(items.first?.listID == list.id)
        #expect(items.first?.name == "Milk")
        #expect(items.first?.quantity == "2L")
    }

    @Test func addItemSetsSortOrderIncrementally() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.createList(name: "Groceries", byUserID: "_alice", byName: "Alice")
        let list = try #require(try ctx.fetch(FetchDescriptor<ShoppingList>()).first)
        try await coord.addItem(to: list, name: "Milk", quantity: "", byUserID: "_alice", byName: "Alice")
        try await coord.addItem(to: list, name: "Eggs", quantity: "", byUserID: "_alice", byName: "Alice")
        let items = try ctx.fetch(FetchDescriptor<ShoppingItem>(sortBy: [SortDescriptor(\.sortOrder)]))
        #expect(items[0].sortOrder == 0)
        #expect(items[1].sortOrder == 1)
    }

    // MARK: - checkItem / uncheckItem

    @Test func checkItemSetsCheckedFields() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.createList(name: "Groceries", byUserID: "_alice", byName: "Alice")
        let list = try #require(try ctx.fetch(FetchDescriptor<ShoppingList>()).first)
        try await coord.addItem(to: list, name: "Milk", quantity: "", byUserID: "_alice", byName: "Alice")
        let item = try #require(try ctx.fetch(FetchDescriptor<ShoppingItem>()).first)
        try await coord.checkItem(item, by: "_bob", byName: "Bob")
        #expect(item.checkedAt != nil)
        #expect(item.checkedByUserID == "_bob")
        #expect(item.checkedByName == "Bob")
    }

    @Test func checkLastItemAutoArchivesList() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.createList(name: "Groceries", byUserID: "_alice", byName: "Alice")
        let list = try #require(try ctx.fetch(FetchDescriptor<ShoppingList>()).first)
        try await coord.addItem(to: list, name: "Milk", quantity: "", byUserID: "_alice", byName: "Alice")
        let item = try #require(try ctx.fetch(FetchDescriptor<ShoppingItem>()).first)
        try await coord.checkItem(item, by: "_bob", byName: "Bob")
        #expect(list.statusRaw == "archived")
        #expect(list.archivedAt != nil)
    }

    @Test func uncheckItemClearsCheckedFields() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.createList(name: "Groceries", byUserID: "_alice", byName: "Alice")
        let list = try #require(try ctx.fetch(FetchDescriptor<ShoppingList>()).first)
        try await coord.addItem(to: list, name: "Milk", quantity: "", byUserID: "_alice", byName: "Alice")
        let item = try #require(try ctx.fetch(FetchDescriptor<ShoppingItem>()).first)
        try await coord.checkItem(item, by: "_bob", byName: "Bob")
        try await coord.uncheckItem(item)
        #expect(item.checkedAt == nil)
        #expect(item.checkedByUserID == nil)
        #expect(item.checkedByName == nil)
    }

    // MARK: - reopenList

    @Test func reopenListResetsAllItemsToUnchecked() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.createList(name: "Groceries", byUserID: "_alice", byName: "Alice")
        let list = try #require(try ctx.fetch(FetchDescriptor<ShoppingList>()).first)
        try await coord.addItem(to: list, name: "Milk", quantity: "", byUserID: "_alice", byName: "Alice")
        let item = try #require(try ctx.fetch(FetchDescriptor<ShoppingItem>()).first)
        try await coord.checkItem(item, by: "_bob", byName: "Bob")
        // list is now archived
        try await coord.reopenList(list)
        #expect(list.statusRaw == "active")
        #expect(list.archivedAt == nil)
        #expect(item.checkedAt == nil)
        #expect(item.checkedByUserID == nil)
    }

    @Test func reopenListPreservesAddedByFields() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        try await coord.createList(name: "Groceries", byUserID: "_alice", byName: "Alice")
        let list = try #require(try ctx.fetch(FetchDescriptor<ShoppingList>()).first)
        try await coord.addItem(to: list, name: "Milk", quantity: "", byUserID: "_alice", byName: "Alice")
        let item = try #require(try ctx.fetch(FetchDescriptor<ShoppingItem>()).first)
        try await coord.checkItem(item, by: "_bob", byName: "Bob")
        try await coord.reopenList(list)
        #expect(item.addedByUserID == "_alice")
        #expect(item.addedByName == "Alice")
    }

    // MARK: - deleteArchivedList

    @Test func deleteArchivedListCascadesToItems() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        try await coord.createList(name: "Groceries", byUserID: "_alice", byName: "Alice")
        let list = try #require(try ctx.fetch(FetchDescriptor<ShoppingList>()).first)
        try await coord.addItem(to: list, name: "Milk", quantity: "", byUserID: "_alice", byName: "Alice")
        let item = try #require(try ctx.fetch(FetchDescriptor<ShoppingItem>()).first)
        try await coord.checkItem(item, by: "_bob", byName: "Bob")
        // list is archived
        try await coord.deleteArchivedList(list)
        let remainingLists = try ctx.fetch(FetchDescriptor<ShoppingList>())
        let remainingItems = try ctx.fetch(FetchDescriptor<ShoppingItem>())
        #expect(remainingLists.isEmpty)
        #expect(remainingItems.isEmpty)
        let deletedItemIDs = await gateway.deletedItemIDs
        let deletedListIDs = await gateway.deletedListIDs
        #expect(deletedItemIDs.contains(item.id))
        #expect(deletedListIDs.contains(list.id))
    }

    // MARK: - handleIncomingZoneChange

    @Test func handleIncomingZoneChangeUpsertsNewList() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let listID = UUID()
        await gateway.seedList(makeListEnvelope(id: listID))
        await coord.handleIncomingZoneChange()
        let lists = try ctx.fetch(FetchDescriptor<ShoppingList>())
        #expect(lists.count == 1)
        #expect(lists.first?.id == listID)
    }

    @Test func handleIncomingZoneChangeUpsertsNewItem() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let listID = UUID()
        await gateway.seedList(makeListEnvelope(id: listID))
        let itemID = UUID()
        await gateway.seedItem(makeItemEnvelope(id: itemID, listID: listID))
        await coord.handleIncomingZoneChange()
        let items = try ctx.fetch(FetchDescriptor<ShoppingItem>())
        #expect(items.count == 1)
        #expect(items.first?.id == itemID)
        #expect(items.first?.listID == listID)
    }

    @Test func handleIncomingZoneChangeSkipsOrphanItem() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        let orphanListID = UUID() // no matching ShoppingList in SwiftData
        await gateway.seedItem(makeItemEnvelope(id: UUID(), listID: orphanListID))
        await coord.handleIncomingZoneChange()
        let items = try ctx.fetch(FetchDescriptor<ShoppingItem>())
        #expect(items.isEmpty)
    }

    @Test func handleIncomingZoneChangeSkipsIncomingActiveListWhenOneAlreadyExists() async throws {
        let (coord, ctx, gateway) = try makeCoordinator()
        // Create local active list
        try await coord.createList(name: "Local List", byUserID: "_alice", byName: "Alice")
        let localList = try #require(try ctx.fetch(FetchDescriptor<ShoppingList>()).first)
        // Seed a different active list from the gateway
        let remoteID = UUID()
        await gateway.seedList(ShoppingListEnvelope(
            id: remoteID, name: "Remote List", createdAt: Date(),
            archivedAt: nil, statusRaw: "active",
            createdByUserID: "_bob", createdByName: "Bob"
        ))
        await coord.handleIncomingZoneChange()
        let allLists = try ctx.fetch(FetchDescriptor<ShoppingList>())
        // Still only one active list (local), remote ignored
        let activeLists = allLists.filter { $0.isActive }
        #expect(activeLists.count == 1)
        #expect(activeLists.first?.id == localList.id)
    }

    @Test func handleIncomingZoneChangeDeletesItemLocally() async throws {
        // Use the same container — insert list + item manually, then use DeletingGateway
        // to avoid the two-container SwiftData brk#1 crash (see CLAUDE.md known pitfall).
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: ShoppingList.self, ShoppingItem.self, configurations: config)
        let ctx = container.mainContext
        let listID = UUID()
        let itemID = UUID()
        // Insert list and item manually
        let list = ShoppingList(); list.id = listID; ctx.insert(list)
        let item = ShoppingItem(); item.id = itemID; item.listID = listID; ctx.insert(item)
        try ctx.save()
        // Confirm item was inserted
        var items = try ctx.fetch(FetchDescriptor<ShoppingItem>())
        #expect(items.count == 1)
        // Use a custom gateway that returns deletions
        let deletingGateway = DeletingGateway(deletedItemIDs: [itemID])
        let coord = ShoppingCoordinator(modelContext: ctx, gateway: deletingGateway)
        await coord.handleIncomingZoneChange()
        items = try ctx.fetch(FetchDescriptor<ShoppingItem>())
        #expect(items.isEmpty)
    }
}

// Minimal helper for the deletion test
final class DeletingGateway: ShoppingGateway, @unchecked Sendable {
    let deletedItemIDs: [UUID]
    init(deletedItemIDs: [UUID]) { self.deletedItemIDs = deletedItemIDs }
    func saveList(_ env: ShoppingListEnvelope) async throws {}
    func saveItem(_ env: ShoppingItemEnvelope) async throws {}
    func deleteList(id: UUID) async throws {}
    func deleteItem(id: UUID) async throws {}
    func fetchChanges(since: Data?) async throws -> ShoppingZoneChanges {
        ShoppingZoneChanges(upsertedLists: [], upsertedItems: [], deletedListIDs: [], deletedItemIDs: deletedItemIDs, newToken: nil)
    }
    func ensureSubscription() async throws {}
}
