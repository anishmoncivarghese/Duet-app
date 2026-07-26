import SwiftUI

struct PairingProgressView: View {
    let message: String
    var showCancel: Bool = true
    let onCancel: () -> Void

    @State private var pulsing = false

    var body: some View {
        VStack(spacing: DSpacing.xl) {
            Spacer()
            Image(systemName: "person.2.fill")
                .font(.system(size: 72))
                .foregroundStyle(DColor.Brand.primary)
                .scaleEffect(pulsing ? 1.12 : 1.0)
                .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulsing)
                .onAppear { pulsing = true }
            Text(message).font(DType.title3).foregroundStyle(DColor.Text.primary)
            Spacer()
            if showCancel {
                SecondaryButton(title: "Cancel") { onCancel() }
                    .padding(.horizontal, DSpacing.xl)
                    .padding(.bottom, DSpacing.xl)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DColor.Surface.base)
    }
}
