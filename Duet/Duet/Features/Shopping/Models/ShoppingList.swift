import Foundation
import SwiftData

@Model
final class ShoppingList {
    var id: UUID = UUID()
    var name: String = ""
    var createdAt: Date = Date()
    var archivedAt: Date? = nil
    var statusRaw: String = "active"
    var createdByUserID: String = ""
    var createdByName: String = ""

    init() {}

    var isActive: Bool { statusRaw == "active" }
}
