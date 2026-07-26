import SwiftUI

struct PrimaryButton: View {
    let title: String
    var isEnabled: Bool = true
    let action: () -> Void
    /// Read inherited disabled state so the button respects parent `.disabled(...)` modifiers.
    /// Without this, the local `isEnabled = true` default would shadow a parent's
    /// `.disabled(true)` via SwiftUI's "closest .disabled wins" semantics.
    @Environment(\.isEnabled) private var envEnabled

    private var effectiveEnabled: Bool { isEnabled && envEnabled }

    var body: some View {
        Button {
            Haptics.impactMedium()
            action()
        } label: {
            Text(title)
                .font(DType.headline)
                .foregroundStyle(DColor.Text.inverse)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(DColor.Brand.primary)
                .clipShape(RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous))
        }
        .disabled(!effectiveEnabled)
        .opacity(effectiveEnabled ? 1.0 : 0.4)
    }
}

#Preview {
    VStack(spacing: DSpacing.m) {
        PrimaryButton(title: "Pair with your partner") { }
        PrimaryButton(title: "Disabled", isEnabled: false) { }
    }
    .padding()
    .background(DColor.Surface.base)
}
