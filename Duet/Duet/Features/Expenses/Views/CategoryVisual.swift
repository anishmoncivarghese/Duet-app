// Duet/Duet/Duet/Features/Expenses/Views/CategoryVisual.swift
import SwiftUI

/// Presentational mapping from a built-in expense category to an SF-symbol icon + tint.
/// Purely view-layer: the model still stores an emoji (used as the fallback for
/// user-created categories). Built-ins are matched by their stable UUID so a user
/// override of a built-in keeps the same icon.
struct CategoryVisual: Sendable {
    let symbol: String
    let tint: Color

    static func forCategory(id: UUID?) -> CategoryVisual? {
        guard let id else { return nil }
        switch id.uuidString.lowercased() {
        case "11111111-0000-0000-0000-000000000000": return .init(symbol: "house.fill",         tint: .indigo) // EMI
        case "11111111-0000-0000-0000-000000000001": return .init(symbol: "basket.fill",        tint: .green)  // Groceries
        case "11111111-0000-0000-0000-000000000002": return .init(symbol: "fork.knife",         tint: .orange) // Food & Dining
        case "11111111-0000-0000-0000-000000000003": return .init(symbol: "fuelpump.fill",      tint: .red)    // Fuel
        case "11111111-0000-0000-0000-000000000004": return .init(symbol: "film.fill",          tint: .purple) // Entertainment
        case "11111111-0000-0000-0000-000000000005": return .init(symbol: "waveform.path.ecg",  tint: .teal)   // Health
        case "11111111-0000-0000-0000-000000000006": return .init(symbol: "bag.fill",           tint: .pink)   // Shopping
        case "11111111-0000-0000-0000-000000000007": return .init(symbol: "lightbulb.fill",     tint: .yellow) // Utilities
        case "11111111-0000-0000-0000-000000000008": return .init(symbol: "airplane",           tint: .blue)   // Travel
        case "11111111-0000-0000-0000-000000000009": return .init(symbol: "shippingbox.fill",   tint: .brown)  // Other
        default: return nil
        }
    }
}

/// Rounded-square tinted icon badge used across the Expenses feature.
/// Renders an SF symbol for built-in categories; falls back to the emoji for custom ones.
struct CategoryIconBadge: View {
    let display: CategoryDisplay?   // nil = "Uncategorised"
    var size: CGFloat = 44

    var body: some View {
        let visual = CategoryVisual.forCategory(id: display?.id)
        let tint = visual?.tint ?? DColor.Text.secondary
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(tint.opacity(0.16))
            .frame(width: size, height: size)
            .overlay {
                if let visual {
                    Image(systemName: visual.symbol)
                        .font(.system(size: size * 0.42, weight: .semibold))
                        .foregroundStyle(tint)
                } else {
                    Text(display?.emoji ?? "📂")
                        .font(.system(size: size * 0.46))
                }
            }
    }
}
