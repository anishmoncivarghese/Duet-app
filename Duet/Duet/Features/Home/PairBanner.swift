import SwiftUI

struct PairBanner: View {
    let onTap: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        Card {
            HStack(spacing: DSpacing.m) {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(DColor.Brand.primary)
                VStack(alignment: .leading, spacing: DSpacing.xxs) {
                    Text("Pair with your partner")
                        .font(DType.headline)
                        .foregroundStyle(DColor.Text.primary)
                    Text("Share chores, meals, and more together.")
                        .font(DType.subheadline)
                        .foregroundStyle(DColor.Text.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(DColor.Text.secondary)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .overlay(alignment: .topTrailing) {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(DColor.Text.secondary)
                        .padding(DSpacing.xs)
                }
                .accessibilityLabel("Dismiss")
            }
        }
    }
}

#Preview {
    PairBanner(onTap: { }, onDismiss: { })
        .padding(DSpacing.l)
        .background(DColor.Surface.base)
}
