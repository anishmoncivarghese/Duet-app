// Duet/Duet/Duet/Features/Shopping/Services/ShoppingGateway.swift
import Foundation

enum ShoppingCoordinatorError: Error, Equatable {
    case activeListAlreadyExists
}

struct ShoppingListEnvelope: Equatable, Sendable {
    let id: UUID
    let name: String
    let createdAt: Date
    let archivedAt: Date?
    let statusRaw: String
    let createdByUserID: String
    let createdByName: String
}

struct ShoppingItemEnvelope: Equatable, Sendable {
    let id: UUID
    let listID: UUID
    let name: String
    let quantity: String
    let categoryRaw: String
    let sortOrder: Int
    let addedByUserID: String
    let addedByName: String
    let checkedAt: Date?
    let checkedByUserID: String?
    let checkedByName: String?
}

struct ShoppingZoneChanges: Equatable, Sendable {
    let upsertedLists: [ShoppingListEnvelope]
    let upsertedItems: [ShoppingItemEnvelope]
    let deletedListIDs: [UUID]
    let deletedItemIDs: [UUID]
    let newToken: Data?
}

protocol ShoppingGateway: Sendable {
    func saveList(_ env: ShoppingListEnvelope) async throws
    func saveItem(_ env: ShoppingItemEnvelope) async throws
    func deleteList(id: UUID) async throws
    func deleteItem(id: UUID) async throws
    func fetchChanges(since: Data?) async throws -> ShoppingZoneChanges
    func ensureSubscription() async throws
}
