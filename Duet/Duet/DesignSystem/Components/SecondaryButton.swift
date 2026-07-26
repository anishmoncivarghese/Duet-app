import SwiftUI

struct SecondaryButton: View {
    let title: String
    var isEnabled: Bool = true
    let action: () -> Void
    /// Read inherited disabled state so the button respects parent `.disabled(...)` modifiers.
    /// See the same comment in `PrimaryButton`.
    @Environment(\.isEnabled) private var envEnabled

    private var effectiveEnabled: Bool { isEnabled && envEnabled }

    var body: some View {
        Button {
            Haptics.impactLight()
            action()
        } label: {
            Text(title)
                .font(DType.headline)
                .foregroundStyle(DColor.Brand.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(DColor.Surface.card)
                .overlay(
                    RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous)
                        .strokeBorder(DColor.Brand.primary, lineWidth: 1.5)
                )
                .clipShape(RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous))
        }
        .disabled(!effectiveEnabled)
        .opacity(effectiveEnabled ? 1.0 : 0.4)
    }
}

#Preview {
    VStack(spacing: DSpacing.m) {
        SecondaryButton(title: "Learn more") { }
        SecondaryButton(title: "Disabled", isEnabled: false) { }
    }
    .padding()
    .background(DColor.Surface.base)
}
