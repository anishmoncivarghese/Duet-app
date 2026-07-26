import Foundation
import SwiftData

@Model
final class ShoppingItem {
    var id: UUID = UUID()
    var listID: UUID = UUID()   // set explicitly by addItem; default is a placeholder
    var name: String = ""
    var quantity: String = ""   // empty = none
    var categoryRaw: String = ShoppingCategory.other.rawValue
    var sortOrder: Int = 0
    var addedByUserID: String = ""
    var addedByName: String = ""
    var checkedAt: Date? = nil
    var checkedByUserID: String? = nil
    var checkedByName: String? = nil

    init() {}

    var isChecked: Bool { checkedAt != nil }
    var category: ShoppingCategory { ShoppingCategory(rawValue: categoryRaw) ?? .other }
}
