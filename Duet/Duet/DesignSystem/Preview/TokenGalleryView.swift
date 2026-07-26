#if DEBUG
import SwiftUI

struct TokenGalleryView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DSpacing.xl) {
                    colors
                    typography
                    spacing
                    components
                }
                .padding(DSpacing.l)
            }
            .background(DColor.Surface.base)
            .navigationTitle("Design Tokens")
            .toolbar { Button("Close") { dismiss() } }
        }
    }

    private var colors: some View {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            SectionHeader(title: "Colors")
            ForEach(DColor.allAssetNames, id: \.self) { name in
                HStack {
                    RoundedRectangle(cornerRadius: 6).fill(Color(name))
                        .frame(width: 40, height: 40)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(DColor.Border.subtle))
                    Text(name).font(DType.subheadline).foregroundStyle(DColor.Text.primary)
                    Spacer()
                }
            }
        }
    }

    private var typography: some View {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            SectionHeader(title: "Typography")
            Text("display").font(DType.display)
            Text("title1").font(DType.title1)
            Text("title2").font(DType.title2)
            Text("title3").font(DType.title3)
            Text("headline").font(DType.headline)
            Text("body").font(DType.body)
            Text("callout").font(DType.callout)
            Text("subheadline").font(DType.subheadline)
            Text("footnote").font(DType.footnote)
            Text("caption").font(DType.caption)
            Text("1,234").font(DType.numericLarge)
        }
    }

    private var spacing: some View {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            SectionHeader(title: "Spacing")
            spacingRow("xxs", DSpacing.xxs)
            spacingRow("xs", DSpacing.xs)
            spacingRow("s", DSpacing.s)
            spacingRow("m", DSpacing.m)
            spacingRow("l", DSpacing.l)
            spacingRow("xl", DSpacing.xl)
            spacingRow("xxl", DSpacing.xxl)
            spacingRow("xxxl", DSpacing.xxxl)
        }
    }

    private func spacingRow(_ name: String, _ value: CGFloat) -> some View {
        HStack {
            Text(name).font(DType.subheadline)
            Rectangle().fill(DColor.Brand.primary).frame(width: value, height: 16)
            Text("\(Int(value))pt").font(DType.caption).foregroundStyle(DColor.Text.secondary)
        }
    }

    private var components: some View {
        VStack(alignment: .leading, spacing: DSpacing.m) {
            SectionHeader(title: "Components")
            Card { Text("Card").font(DType.title3).foregroundStyle(DColor.Text.primary) }
            PrimaryButton(title: "Primary") { }
            SecondaryButton(title: "Secondary") { }
            HStack(spacing: DSpacing.s) {
                StatusPill(text: "primary", tone: .primary)
                StatusPill(text: "accent", tone: .accent)
                StatusPill(text: "success", tone: .success)
                StatusPill(text: "warning", tone: .warning)
                StatusPill(text: "error", tone: .error)
            }
        }
    }
}

#Preview {
    TokenGalleryView()
}
#endif
