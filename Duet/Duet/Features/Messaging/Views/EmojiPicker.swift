import SwiftUI

struct EmojiPicker: View {
    @Binding var selection: String
    private let emojis = [
        "💭", "💬", "💖", "✨", "🌙", "🌊", "🌸", "🍰", "🎵", "🌺",
        "🦋", "🌈", "🎨", "📖", "🏡", "🌻", "🍵", "🎯", "💪", "🙏",
        "😊", "❤️", "🔥", "⭐", "🌟", "💡", "🎉", "🎊", "🌹", "🌷",
        "🍓", "🌴", "🏖️", "🌅", "🎭", "🎪", "🎠", "🎡", "🎢", "🎏",
        "🦄", "🐝", "🌮", "🍕", "🎮", "📷", "🎸", "🎹", "🎺", "🎻",
        "🏆", "🥇", "🎖️", "🏅", "🎀", "🎁", "🧸", "🪆", "🫶", "💝"
    ]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                ForEach(emojis, id: \.self) { emoji in
                    Button {
                        selection = emoji
                    } label: {
                        Text(emoji).font(.system(size: 30))
                            .frame(width: 44, height: 44)
                            .background(
                                selection == emoji ? DColor.Brand.accent.opacity(0.25) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
    }
}
