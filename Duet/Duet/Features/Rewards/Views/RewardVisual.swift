// Duet/Duet/Duet/Features/Rewards/Views/RewardVisual.swift
import SwiftUI

/// Presentational tint for a reward, keyed off its SF-symbol name. View-layer only —
/// the `RewardItem` model is untouched. Custom rewards (gift.fill) fall back to the brand tint.
enum RewardVisual {
    /// Pickable icon library for rewards — the original six presets plus a spread of
    /// date-night / treat themes. Order = display order in the picker.
    static let library: [String] = [
        "gift.fill", "hand.raised.fill", "film.fill", "cup.and.saucer.fill",
        "checkmark.circle.fill", "fork.knife", "bed.double.fill", "sparkles",
        "heart.fill", "popcorn.fill", "gamecontroller.fill", "music.note",
        "birthday.cake.fill", "cart.fill", "figure.walk", "book.fill",
        "camera.fill", "airplane", "moon.stars.fill", "sun.max.fill",
        "pawprint.fill", "car.fill", "leaf.fill", "tshirt.fill"
    ]

    static func tint(for iconName: String) -> Color {
        switch iconName {
        case "hand.raised.fill":        return .pink
        case "film.fill":               return .purple
        case "cup.and.saucer.fill":     return .orange
        case "checkmark.circle.fill":   return .green
        case "fork.knife":              return Color(red: 0.80, green: 0.35, blue: 0.30)
        case "bed.double.fill":         return .blue
        case "sparkles":                return .orange
        case "heart.fill":              return .red
        case "popcorn.fill":            return .orange
        case "gamecontroller.fill":     return .indigo
        case "music.note":              return .purple
        case "birthday.cake.fill":      return .pink
        case "cart.fill":               return .teal
        case "figure.walk":             return .mint
        case "book.fill":               return .brown
        case "camera.fill":             return .blue
        case "airplane":                return .cyan
        case "moon.stars.fill":         return .indigo
        case "sun.max.fill":            return .yellow
        case "pawprint.fill":           return .brown
        case "car.fill":                return .gray
        case "leaf.fill":               return .green
        case "tshirt.fill":             return .teal
        default:                        return DColor.Brand.primary
        }
    }
}

/// Horizontally scrolling icon chooser used when adding or editing a reward.
/// Renders every icon in `RewardVisual.library` as a tappable badge with a
/// selection ring around the current choice.
struct RewardIconPicker: View {
    @Binding var selection: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSpacing.s) {
                ForEach(RewardVisual.library, id: \.self) { name in
                    Button {
                        selection = name
                    } label: {
                        RewardIconBadge(iconName: name, size: 44)
                            .overlay(
                                RoundedRectangle(cornerRadius: 44 * 0.27, style: .continuous)
                                    .strokeBorder(
                                        selection == name
                                            ? RewardVisual.tint(for: name)
                                            : .clear,
                                        lineWidth: 2.5
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(name))
                    .accessibilityAddTraits(selection == name ? .isSelected : [])
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 2)
        }
    }
}

/// Rounded-square tinted icon badge for a reward.
struct RewardIconBadge: View {
    let iconName: String
    var size: CGFloat = 44

    var body: some View {
        let tint = RewardVisual.tint(for: iconName)
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(tint.opacity(0.16))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: iconName)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(tint)
            }
    }
}
