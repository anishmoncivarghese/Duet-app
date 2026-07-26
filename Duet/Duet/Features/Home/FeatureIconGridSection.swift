import SwiftUI

// MARK: - Model

struct FeatureIconConfig: Identifiable {
    let id: String
    let title: String
    let systemImage: String
    let color: Color
    let status: String?
}

// MARK: - Grid

struct FeatureIconGridSection: View {
    let icons: [FeatureIconConfig]
    let onSelect: (String) -> Void

    private static let perPage = 9   // 3 rows × 3 cols per page
    private static let columnCount = 3
    private static let cardHeight: CGFloat = 100
    private static let gridSpacing = DSpacing.m
    // +24 breathing room so the bottom row's rounded corners + drop-shadow aren't
    // clipped by the paged TabView's fixed height.
    private static let pageHeight: CGFloat = cardHeight * 3 + gridSpacing * 2 + 24

    private var pages: [[FeatureIconConfig?]] {
        let count = Self.perPage
        let pageCount = max(1, (icons.count + count - 1) / count)
        return (0..<pageCount).map { page in
            (0..<count).map { slot in
                let idx = page * count + slot
                return idx < icons.count ? icons[idx] : nil
            }
        }
    }

    @State private var currentPage = 0

    var body: some View {
        VStack(spacing: DSpacing.m) {
            TabView(selection: $currentPage) {
                ForEach(Array(pages.enumerated()), id: \.offset) { idx, page in
                    FeatureIconPage(
                        items: page,
                        cardHeight: Self.cardHeight,
                        onSelect: onSelect
                    )
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: Self.pageHeight)

            if pages.count > 1 {
                HStack(spacing: 6) {
                    ForEach(0..<pages.count, id: \.self) { idx in
                        Circle()
                            .fill(idx == currentPage ? DColor.Brand.primary : DColor.Border.subtle)
                            .frame(width: idx == currentPage ? 8 : 6, height: idx == currentPage ? 8 : 6)
                            .animation(.easeInOut(duration: 0.2), value: currentPage)
                    }
                }
            }
        }
    }
}

// MARK: - Page

private struct FeatureIconPage: View {
    let items: [FeatureIconConfig?]
    let cardHeight: CGFloat
    let onSelect: (String) -> Void

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: DSpacing.m),
        count: 3
    )

    var body: some View {
        LazyVGrid(columns: columns, spacing: DSpacing.m) {
            ForEach(0..<items.count, id: \.self) { idx in
                if let item = items[idx] {
                    Button { onSelect(item.id) } label: {
                        FeatureIconCard(config: item, height: cardHeight)
                    }
                    .buttonStyle(.plain)
                } else {
                    FeatureIconPlaceholder(height: cardHeight)
                }
            }
        }
        .padding(.horizontal, DSpacing.l)
    }
}

// MARK: - Card

struct FeatureIconCard: View {
    let config: FeatureIconConfig
    let height: CGFloat

    var body: some View {
        VStack(spacing: DSpacing.xs) {
            ZStack {
                RoundedRectangle(cornerRadius: DRadius.md, style: .continuous)
                    .fill(config.color.opacity(0.15))
                    .frame(width: 52, height: 52)
                Image(systemName: config.systemImage)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(config.color)
            }
            Text(config.title)
                .font(DType.footnote)
                .fontWeight(.medium)
                .foregroundStyle(DColor.Text.primary)
                .lineLimit(1)
            if let status = config.status {
                Text(status)
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(DColor.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous)
                .stroke(DColor.Border.subtle, lineWidth: 1)
        )
        .dShadow(DShadow.medium)
    }
}

// MARK: - Placeholder

private struct FeatureIconPlaceholder: View {
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: DRadius.lg, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .foregroundStyle(DColor.Border.subtle)
            .frame(maxWidth: .infinity)
            .frame(height: height)
    }
}
