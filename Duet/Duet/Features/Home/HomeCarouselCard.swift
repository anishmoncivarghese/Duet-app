// Duet/Duet/Duet/Features/Home/HomeCarouselCard.swift
import SwiftUI

/// One premium, uniform summary card for the Home carousel — eyebrow label +
/// serif headline + a tap-through detail row, in the warm card style. All carousel
/// pages share this format so the carousel reads as one cohesive set.
struct HomeCarouselCard: View {
    let eyebrow: String
    let headline: String
    let detail: String
    let icon: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Card {
                VStack(alignment: .leading, spacing: DSpacing.xs) {
                    HStack {
                        Text(eyebrow.uppercased())
                            .font(DType.caption.weight(.semibold))
                            .tracking(1.5)
                            .foregroundStyle(accent)
                        Spacer()
                        Image(systemName: icon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(accent)
                            .frame(width: 28, height: 28)
                            .background(accent.opacity(0.15), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    Text(headline)
                        .font(DType.serifTitle)
                        .foregroundStyle(DColor.Text.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    // Full-width hairline separating the headline from the action row.
                    Rectangle()
                        .fill(DColor.Border.subtle)
                        .frame(height: 1)
                        .padding(.bottom, 2)
                    HStack(spacing: 4) {
                        Text(detail)
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(DColor.Text.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
        // Inset the card from the paged TabView's edges so its soft drop-shadow has
        // room to fall WITHIN the page bounds — otherwise the page clips it into a
        // hard rectangular cut (most visible in light mode).
        .padding(.horizontal, DSpacing.m)
        .padding(.vertical, DSpacing.l)
    }
}
