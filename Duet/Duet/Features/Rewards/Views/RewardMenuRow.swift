// Duet/Duet/Duet/Features/Rewards/Views/RewardMenuRow.swift
import SwiftUI

struct RewardMenuRow: View {
    let item: RewardItem
    let canAfford: Bool
    let redeem: () -> Void

    var body: some View {
        let tint = RewardVisual.tint(for: item.iconName)
        HStack(spacing: DSpacing.m) {
            RewardIconBadge(iconName: item.iconName, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(DType.headline)
                    .foregroundStyle(DColor.Text.primary)
                    .lineLimit(2)
                Text("\(item.cost) pts")
                    .font(DType.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
            }
            Spacer(minLength: DSpacing.s)
            Button("Redeem", action: redeem)
                .disabled(!canAfford)
                .font(DType.subheadline).fontWeight(.semibold)
                .foregroundStyle(canAfford ? .white : DColor.Text.secondary)
                .padding(.horizontal, 18).padding(.vertical, 9)
                .background(canAfford ? DColor.Brand.primary : DColor.Surface.elevated, in: Capsule())
                .shadow(color: canAfford ? DColor.Brand.primary.opacity(0.4) : .clear, radius: 8, y: 2)
        }
        .padding(.vertical, DSpacing.s)
    }
}
