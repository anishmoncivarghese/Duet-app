import SwiftUI

struct ComposerView: View {
    @Environment(MessagingCoordinator.self) private var coordinator: MessagingCoordinator?
    @Binding var text: String
    var thread: Thread
    var onSendText: (String) -> Void

    // Photo attachment (the "+") and voice notes (the mic) are deferred to v1.1.
    // Their send/render code remains in MessagingCoordinator / MessageBubbleView so
    // existing media messages still display; only the composer entry points are hidden.

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        HStack(spacing: 8) {
            TextField("Message", text: $text, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(DColor.Surface.elevated)
                .clipShape(Capsule())

            Button {
                onSendText(trimmed)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(trimmed.isEmpty ? DColor.Brand.accent.opacity(0.4) : DColor.Brand.accent)
            }
            .accessibilityLabel("Send")
            .disabled(trimmed.isEmpty)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(DColor.Surface.elevated)
    }
}
