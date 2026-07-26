import SwiftUI

struct SectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack {
            Text(title)
                .font(DType.title3)
                .foregroundStyle(DColor.Text.primary)
            Spacer()
            trailing()
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(title: String) {
        self.init(title: title, trailing: { EmptyView() })
    }
}

#Preview {
    VStack(spacing: DSpacing.l) {
        SectionHeader(title: "Today")
        SectionHeader(title: "Tonight's Menu") {
            Text("Edit").font(DType.subheadline).foregroundStyle(DColor.Brand.primary)
        }
    }
    .padding()
    .background(DColor.Surface.base)
}
