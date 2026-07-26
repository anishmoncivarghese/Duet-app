import SwiftData
import SwiftUI

struct ShoppingHomeTile: View {
    @Query(filter: #Predicate<ShoppingList> { $0.statusRaw == "active" })
    private var activeLists: [ShoppingList]

    @Query(filter: #Predicate<ShoppingItem> { $0.checkedAt == nil })
    private var uncheckedItems: [ShoppingItem]

    private var activeList: ShoppingList? { activeLists.first }

    private var remainingCount: Int {
        guard let list = activeList else { return 0 }
        let id = list.id
        return uncheckedItems.filter { $0.listID == id }.count
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: DSpacing.xs) {
                Text("Lists")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                if let list = activeList {
                    if remainingCount == 0 {
                        Text("All done! 🛒")
                            .font(DType.subheadline)
                            .foregroundStyle(.green)
                    } else {
                        Text(list.name)
                            .font(DType.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(DColor.Text.primary)
                    }
                } else {
                    Text("Start a list →")
                        .font(DType.subheadline)
                        .foregroundStyle(DColor.Brand.primary)
                }
            }
            Spacer()
            if activeList != nil, remainingCount > 0 {
                Text("\(remainingCount) left")
                    .font(DType.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(DColor.Brand.primary, in: Capsule())
            }
        }
        .padding()
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: 16))
    }
}
