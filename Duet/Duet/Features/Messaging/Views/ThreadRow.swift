import SwiftUI

struct ThreadRow: View {
    let row: ThreadListRow

    var body: some View {
        HStack(spacing: DSpacing.m) {
            iconCircle
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(row.title).font(DType.subheadline).fontWeight(.semibold)
                    Spacer()
                    Text(ThreadDateFormatter.string(for: row.lastActivity))
                        .font(DType.caption).foregroundStyle(.secondary)
                }
                if !row.messagePreview.isEmpty {
                    Text(row.messagePreview).font(DType.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .padding(.vertical, DSpacing.xs)
    }

    @ViewBuilder private var iconCircle: some View {
        Text(row.emoji).font(.system(size: 18))
            .frame(width: 36, height: 36)
            .background(
                row.kind == .standalone
                    ? DColor.Brand.accent.opacity(0.20)
                    : DColor.Brand.accent.opacity(0.10)
            )
            .clipShape(
                row.kind == .standalone
                    ? AnyShape(Circle())
                    : AnyShape(RoundedRectangle(cornerRadius: 8))
            )
    }
}
