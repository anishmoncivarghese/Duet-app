import SwiftUI

// swiftlint:disable identifier_name
struct DShadowStyle {
    let color: Color
    let radius: CGFloat
    let y: CGFloat
}

enum DShadow {
    static let none = DShadowStyle(color: .clear, radius: 0, y: 0)
    static let low = DShadowStyle(color: .black.opacity(0.05), radius: 3, y: 1)
    static let medium = DShadowStyle(color: .black.opacity(0.08), radius: 12, y: 4)
    static let high = DShadowStyle(color: .black.opacity(0.12), radius: 24, y: 8)
}
// swiftlint:enable identifier_name

extension View {
    func dShadow(_ style: DShadowStyle) -> some View {
        shadow(color: style.color, radius: style.radius, x: 0, y: style.y)
    }
}
