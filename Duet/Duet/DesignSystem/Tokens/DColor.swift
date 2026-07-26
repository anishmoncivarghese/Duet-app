import SwiftUI

/// Color tokens for Duet's design system.
/// Each static property maps to a named color in Assets.xcassets/Colors.
enum DColor {
    enum Brand {
        static let primary      = Color("brand.primary")
        static let primaryMuted = Color("brand.primaryMuted")
        static let accent       = Color("brand.accent")
        static let accentMuted  = Color("brand.accentMuted")
    }

    enum Surface {
        static let base     = Color("surface.base")
        static let card     = Color("surface.card")
        static let elevated = Color("surface.elevated")
    }

    enum Text {
        static let primary   = Color("text.primary")
        static let secondary = Color("text.secondary")
        static let inverse   = Color("text.inverse")
    }

    enum Border {
        static let subtle = Color("border.subtle")
    }

    enum Semantic {
        static let success = Color("semantic.success")
        static let warning = Color("semantic.warning")
        static let error   = Color("semantic.error")
    }

    /// All asset catalog names used by DColor. Kept in sync by hand; the
    /// `allColorTokensResolve` test enforces every entry here exists.
    static let allAssetNames: [String] = [
        "brand.primary", "brand.primaryMuted", "brand.accent", "brand.accentMuted",
        "surface.base", "surface.card", "surface.elevated",
        "text.primary", "text.secondary", "text.inverse",
        "border.subtle",
        "semantic.success", "semantic.warning", "semantic.error"
    ]
}
