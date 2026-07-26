// Duet/Duet/Features/Chores/Views/PointsBalanceBar.swift
import SwiftUI

struct PointsBalanceBar: View {
    let myPoints: Int
    let partnerPoints: Int
    let myName: String
    let partnerName: String

    private var total: Int { max(myPoints + partnerPoints, 1) }
    private var myFraction: Double { Double(myPoints) / Double(total) }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Label("\(myName) — \(myPoints) pts", systemImage: "bolt.fill")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                Spacer()
                Text("\(partnerName) — \(partnerPoints) pts")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(DColor.Surface.elevated)
                        .frame(height: 6)
                    Capsule()
                        .fill(LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * myFraction, height: 6)
                }
            }
            .frame(height: 6)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}
