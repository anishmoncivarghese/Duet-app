import SwiftUI

struct ReactionPicker: View {
    let onPick: (String) -> Void
    private let emojis = ["❤️", "👍", "😂", "😢", "🔥"]

    var body: some View {
        HStack(spacing: 12) {
            ForEach(emojis, id: \.self) { emoji in
                Button { onPick(emoji) } label: {
                    Text(emoji).font(.system(size: 28))
                }
            }
        }
        .padding(8)
        .background(.thinMaterial, in: Capsule())
    }
}
