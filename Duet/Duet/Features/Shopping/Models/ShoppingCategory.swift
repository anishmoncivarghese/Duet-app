// Duet/Duet/Features/Shopping/Models/ShoppingCategory.swift
import SwiftUI

/// Common shopping categories used to group items in a list. Stored as `categoryRaw`
/// on `ShoppingItem`; `.other` is the default for items with no/unknown category.
enum ShoppingCategory: String, CaseIterable, Identifiable, Sendable {
    case produce, dairy, meat, bakery, frozen, pantry
    case beverages, snacks, household, personalCare, electronics, clothing, other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .produce: "Produce"
        case .dairy: "Dairy & Eggs"
        case .meat: "Meat & Seafood"
        case .bakery: "Bakery"
        case .frozen: "Frozen"
        case .pantry: "Pantry"
        case .beverages: "Beverages"
        case .snacks: "Snacks"
        case .household: "Household"
        case .personalCare: "Personal Care"
        case .electronics: "Electronics"
        case .clothing: "Clothing"
        case .other: "Other"
        }
    }

    var iconName: String {
        switch self {
        case .produce: "leaf.fill"
        case .dairy: "cup.and.saucer.fill"
        case .meat: "fish.fill"
        case .bakery: "birthday.cake.fill"
        case .frozen: "snowflake"
        case .pantry: "archivebox.fill"
        case .beverages: "wineglass.fill"
        case .snacks: "popcorn.fill"
        case .household: "house.fill"
        case .personalCare: "sparkles"
        case .electronics: "bolt.fill"
        case .clothing: "tshirt.fill"
        case .other: "cart.fill"
        }
    }

    /// Accent colour for the section header + the item's quantity pill.
    var tint: Color {
        switch self {
        case .produce: .green
        case .dairy: Color(red: 0.85, green: 0.65, blue: 0.13)   // amber
        case .meat: .red
        case .bakery: .brown
        case .frozen: .cyan
        case .pantry: .orange
        case .beverages: .teal
        case .snacks: .pink
        case .household: .purple
        case .personalCare: Color(red: 0.91, green: 0.40, blue: 0.60)  // rose
        case .electronics: .blue
        case .clothing: .indigo
        case .other: Color(.systemGray)
        }
    }

    /// Display order — groceries first (store-aisle order), general goods after, Other last.
    var sortOrder: Int { ShoppingCategory.allCases.firstIndex(of: self) ?? 99 }
}
