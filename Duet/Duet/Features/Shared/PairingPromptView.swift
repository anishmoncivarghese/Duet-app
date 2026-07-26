import SwiftUI

/// Shown when a feature requires pairing but the user hasn't paired yet.
/// Replaces blank/crash screens with an informative prompt that drives pairing.
struct PairingPromptView: View {
    let icon: String
    let iconColor: Color
    let title: String
    let description: String
    let partnerBenefit: String

    var body: some View {
        VStack(spacing: DSpacing.xl) {
            Spacer()

            // Icon
            ZStack {
                RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous)
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 80, height: 80)
                Image(systemName: icon)
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(iconColor)
            }

            // Text
            VStack(spacing: DSpacing.s) {
                Text(title)
                    .font(DType.title2.weight(.bold))
                    .foregroundStyle(DColor.Text.primary)
                    .multilineTextAlignment(.center)

                Text(description)
                    .font(DType.subheadline)
                    .foregroundStyle(DColor.Text.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
            }

            // Partner benefit callout
            HStack(spacing: DSpacing.s) {
                Image(systemName: "person.2.fill")
                    .font(DType.caption.weight(.semibold))
                    .foregroundStyle(DColor.Brand.primary)
                Text(partnerBenefit)
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
            }
            .padding(.horizontal, DSpacing.m)
            .padding(.vertical, DSpacing.s)
            .background(DColor.Brand.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))

            Spacer()
        }
        .padding(.horizontal, DSpacing.xxl)
        .background(DColor.Surface.base)
        .navigationBarTitleDisplayMode(.inline)
    }
}
