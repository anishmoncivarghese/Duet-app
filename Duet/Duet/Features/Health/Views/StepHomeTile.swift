// Duet/Duet/Duet/Features/Health/Views/StepHomeTile.swift
import SwiftUI

struct StepHomeTile: View {
    let coordinator: StepCoordinator

    var body: some View {
        Card {
            HStack(spacing: DSpacing.m) {
                Image(systemName: "figure.walk")
                    .font(.system(size: 28))
                    .foregroundStyle(Color(red: 0.2, green: 0.7, blue: 0.4))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Step Counter")
                        .font(DType.headline)
                        .foregroundStyle(DColor.Text.primary)
                    if let mine = coordinator.mySettings() {
                        let pct = mine.stepGoal > 0
                            ? Int(Double(mine.stepCount) / Double(mine.stepGoal) * 100) : 0
                        Text("\(mine.stepCount) / \(mine.stepGoal) · \(pct)%")
                            .font(DType.subheadline)
                            .foregroundStyle(DColor.Text.secondary)
                    }
                    if let partner = coordinator.partnerEntry() {
                        let hit = partner.stepCount >= partner.stepGoal
                        Text("\(coordinator.partnerDisplayName) \(hit ? "✅ " : "")\(partner.stepCount) / \(partner.stepGoal)")
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                    }
                }
                Spacer()
            }
        }
    }
}
