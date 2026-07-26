// Duet/Duet/Duet/Features/Health/Views/OurStoryPlaceholderView.swift
import SwiftUI

struct OurStoryPlaceholderView: View {
    private let purple = Color(red: 0.55, green: 0.45, blue: 0.85)

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(spacing: DSpacing.xl) {
                ZStack {
                    RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous)
                        .fill(purple.opacity(0.15))
                        .frame(width: 96, height: 96)
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(purple)
                }

                VStack(spacing: DSpacing.m) {
                    Text("Our Story")
                        .font(DType.title2.weight(.bold))
                        .foregroundStyle(DColor.Text.primary)

                    Text("A private space to share your perspective on difficult moments — and what brought you back together.")
                        .font(DType.body)
                        .foregroundStyle(DColor.Text.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .frame(maxWidth: .infinity)
                }

                Text("Coming in a future update")
                    .font(DType.subheadline.weight(.medium))
                    .foregroundStyle(purple)
                    .padding(.horizontal, DSpacing.l)
                    .padding(.vertical, DSpacing.s)
                    .background(purple.opacity(0.1), in: Capsule())
            }
            .padding(.horizontal, DSpacing.l)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
        .navigationTitle("Our Story")
        .navigationBarTitleDisplayMode(.inline)
    }
}
