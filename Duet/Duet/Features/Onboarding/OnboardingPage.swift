import SwiftUI

struct OnboardingPage: View {
    let systemImage: String
    let title: String
    let bodyText: String

    var body: some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Image("LogoMark")
                .resizable().scaledToFit()
                .frame(width: 72, height: 72)
            Image(systemName: systemImage)
                .font(.system(size: 96, weight: .light))
                .foregroundStyle(DColor.Brand.primary.opacity(0.6))
                .padding(.vertical, DSpacing.l)
            Text(title)
                .font(DType.title1)
                .foregroundStyle(DColor.Text.primary)
                .multilineTextAlignment(.center)
            Text(bodyText)
                .font(DType.body)
                .foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DSpacing.xl)
            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }
}

#Preview {
    OnboardingPage(
        systemImage: "person.2",
        title: "MyDuet is for two.",
        bodyText: "Together in everything."
    )
}
