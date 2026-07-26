import SwiftUI

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String
    var primaryCTA: (title: String, action: () -> Void)?

    var body: some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Image(systemName: systemImage)
                .font(.system(size: 56, weight: .regular))
                .foregroundStyle(DColor.Brand.primary.opacity(0.35))
            VStack(spacing: DSpacing.s) {
                Text(title)
                    .font(DType.title2)
                    .foregroundStyle(DColor.Text.primary)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(DType.body)
                    .foregroundStyle(DColor.Text.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, DSpacing.xl)
            }
            if let cta = primaryCTA {
                PrimaryButton(title: cta.title, action: cta.action)
                    .padding(.horizontal, DSpacing.xl)
                    .padding(.top, DSpacing.l)
            }
            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }
}

#Preview("Neutral") {
    EmptyStateView(
        systemImage: "house",
        title: "Welcome to MyDuet",
        message: "Cards and quick actions will appear here as you add chores, meals, and more.",
        primaryCTA: nil
    )
}

#Preview("With CTA") {
    EmptyStateView(
        systemImage: "calendar",
        title: "Nothing planned yet",
        message: "Your weekly chore plan will live here.",
        primaryCTA: ("Add a plan", { })
    )
}
