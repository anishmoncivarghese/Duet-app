import SwiftUI

struct AlreadyPairedGuardView: View {
    let existingPartnerName: String?
    let onUnpairAndContinue: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Image(systemName: "person.2.slash.fill").font(.system(size: 48)).foregroundStyle(DColor.Brand.primary)
            Text("You're already paired").font(DType.title2).foregroundStyle(DColor.Text.primary)
            Text("Unpair from \(existingPartnerName ?? "your current partner") first to pair with a new partner. Your shared data stays safe for 30 days.")
                .font(DType.body).foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DSpacing.xl)
            Spacer()
            PrimaryButton(title: "Unpair and continue", action: onUnpairAndContinue)
                .padding(.horizontal, DSpacing.xl)
            SecondaryButton(title: "Cancel", action: onCancel)
                .padding(.horizontal, DSpacing.xl)
                .padding(.bottom, DSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }
}
