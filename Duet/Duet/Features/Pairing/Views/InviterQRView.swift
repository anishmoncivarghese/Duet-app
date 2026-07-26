import SwiftUI

struct InviterQRView: View {
    let state: InviteState
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: DSpacing.l) {
            Text("Hand your phone to your partner")
                .font(DType.title3)
                .foregroundStyle(DColor.Text.primary)
                .multilineTextAlignment(.center)
                .padding(.top, DSpacing.xl)

            QRCodeView(payload: state.shareURL.absoluteString, size: 280)
                .padding(DSpacing.l)
                .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: DRadius.lg))

            VStack(spacing: DSpacing.xs) {
                Text("Or enter this code")
                    .font(DType.subheadline).foregroundStyle(DColor.Text.secondary)
                Text(formatted(state.manualCode))
                    .font(DType.numericLarge)
                    .foregroundStyle(DColor.Text.primary)
                    .textSelection(.enabled)
                    .monospaced()
            }
            Spacer()
            SecondaryButton(title: "Cancel") { onCancel() }
                .padding(.horizontal, DSpacing.xl)
                .padding(.bottom, DSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }

    private func formatted(_ code: String) -> String {
        guard code.count == 9 else { return code }
        let c = Array(code)
        return "\(String(c[0..<3])) \(String(c[3..<6])) \(String(c[6..<9]))"
    }
}
