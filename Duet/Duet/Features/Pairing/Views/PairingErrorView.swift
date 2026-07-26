import SwiftUI

struct PairingErrorView: View {
    let error: PairingError
    let showSecondary: Bool
    let onPrimary: () -> Void
    let onSecondary: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(DColor.Semantic.error)
            Text(error.userFacing.title).font(DType.title2).foregroundStyle(DColor.Text.primary)
            Text(error.userFacing.body)
                .font(DType.body).foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, DSpacing.xl)
            Spacer()
            PrimaryButton(title: primaryTitle, action: onPrimary)
                .padding(.horizontal, DSpacing.xl)
            if showSecondary {
                SecondaryButton(title: "Use a code instead", action: onSecondary)
                    .padding(.horizontal, DSpacing.xl)
            }
            Button("Cancel pairing", action: onDismiss)
                .foregroundStyle(DColor.Text.secondary)
                .padding(.bottom, DSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }

    private var primaryTitle: String {
        switch error.recovery {
        case .retry: return "Try again"
        case .regenerate: return "Generate new code"
        case .openSettings: return "Open Settings"
        case .dismiss: return "Close"
        case .unpairAndContinue: return "Unpair and continue"
        }
    }
}
