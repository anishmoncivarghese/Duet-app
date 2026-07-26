import SwiftUI

struct StatusPill: View {
    enum Tone { case primary, accent, success, warning, error }

    let text: String
    var tone: Tone = .primary

    var body: some View {
        Text(text)
            .font(DType.caption)
            .foregroundStyle(foreground)
            .padding(.horizontal, DSpacing.s)
            .padding(.vertical, DSpacing.xxs)
            .background(background)
            .clipShape(Capsule())
    }

    private var foreground: Color {
        switch tone {
        case .primary: DColor.Brand.primary
        case .accent:  DColor.Brand.accent
        case .success: DColor.Semantic.success
        case .warning: DColor.Semantic.warning
        case .error:   DColor.Semantic.error
        }
    }

    private var background: Color {
        switch tone {
        case .primary: DColor.Brand.primaryMuted
        case .accent:  DColor.Brand.accentMuted
        case .success: DColor.Semantic.success.opacity(0.14)
        case .warning: DColor.Semantic.warning.opacity(0.14)
        case .error:   DColor.Semantic.error.opacity(0.14)
        }
    }
}

#Preview {
    VStack(spacing: DSpacing.s) {
        StatusPill(text: "Tonight", tone: .primary)
        StatusPill(text: "Done", tone: .success)
        StatusPill(text: "Overdue", tone: .warning)
        StatusPill(text: "Removed", tone: .error)
    }
    .padding()
    .background(DColor.Surface.base)
}
