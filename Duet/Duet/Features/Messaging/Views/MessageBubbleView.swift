import SwiftUI
import UIKit

struct MessageBubbleView: View {
    @Environment(MessagingCoordinator.self) private var coordinator: MessagingCoordinator?
    let message: Message

    var body: some View {
        VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
            HStack {
                if isMine { Spacer(minLength: 40) }
                content
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(isMine ? DColor.Brand.accent : DColor.Surface.elevated)
                    .foregroundStyle(isMine ? Color.white : DColor.Text.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .contextMenu {
                        Button("❤️") { Task { try? await coordinator?.react("❤️", to: message) } }
                        Button("👍") { Task { try? await coordinator?.react("👍", to: message) } }
                        Button("😂") { Task { try? await coordinator?.react("😂", to: message) } }
                        Button("😢") { Task { try? await coordinator?.react("😢", to: message) } }
                        Button("🔥") { Task { try? await coordinator?.react("🔥", to: message) } }
                    }
                if !isMine { Spacer(minLength: 40) }
            }
            if let reactions = message.reactions, !reactions.isEmpty {
                HStack(spacing: 4) {
                    if isMine { Spacer(minLength: 40) }
                    ForEach(reactionCounts(reactions), id: \.emoji) { count in
                        Text("\(count.emoji) \(count.count)")
                            .font(DType.caption)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(DColor.Surface.elevated, in: Capsule())
                    }
                    if !isMine { Spacer(minLength: 40) }
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch message.contentKindRaw {
        case MessageContentKind.text.rawValue:
            Text(coordinator?.decryptedText(for: message) ?? "🔒")
        case MessageContentKind.voice.rawValue:
            voiceContent
        case MessageContentKind.photo.rawValue:
            photoContent
        default:
            Text("🔒")
        }
    }

    private var voiceContent: some View {
        let meta = coordinator?.voicePreviewMeta(for: message)
        return Label("Voice note · \(format(meta?.durationSeconds ?? 0))",
                     systemImage: "mic.fill")
    }

    private var photoContent: some View {
        let meta = coordinator?.photoPreviewMeta(for: message)
        return Group {
            if let data = meta?.thumbnailJPEG, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fit)
                    .frame(maxWidth: 220, maxHeight: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                Label("Photo", systemImage: "photo.fill")
            }
        }
    }

    private var isMine: Bool {
        message.senderUserRecordName == coordinator?.myUserRecordNamePublic
    }
    private func format(_ seconds: Double) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }

    private func reactionCounts(_ reactions: [Reaction]) -> [(emoji: String, count: Int)] {
        Dictionary(grouping: reactions, by: \.emoji)
            .map { (emoji: $0.key, count: $0.value.count) }
            .sorted { $0.count > $1.count }
    }
}
