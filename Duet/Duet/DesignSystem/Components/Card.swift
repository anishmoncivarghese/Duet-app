import SwiftUI

struct Card<Content: View>: View {
    var padding: CGFloat = DSpacing.l
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(DColor.Surface.card)
            .clipShape(RoundedRectangle(cornerRadius: DRadius.md, style: .continuous))
            // Hairline border separates the card from the base in DARK mode (where a
            // black drop-shadow can't show); the soft shadow gives the lift in LIGHT.
            .overlay(
                RoundedRectangle(cornerRadius: DRadius.md, style: .continuous)
                    .stroke(DColor.Border.subtle, lineWidth: 1)
            )
            .dShadow(DShadow.medium)
    }
}

#Preview("Light") {
    Card {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            Text("Today's Chores").font(DType.title3).foregroundStyle(DColor.Text.primary)
            Text("3 remaining").font(DType.body).foregroundStyle(DColor.Text.secondary)
        }
    }
    .padding()
    .background(DColor.Surface.base)
}

#Preview("Dark") {
    Card {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            Text("Today's Chores").font(DType.title3).foregroundStyle(DColor.Text.primary)
            Text("3 remaining").font(DType.body).foregroundStyle(DColor.Text.secondary)
        }
    }
    .padding()
    .background(DColor.Surface.base)
    .preferredColorScheme(.dark)
}
