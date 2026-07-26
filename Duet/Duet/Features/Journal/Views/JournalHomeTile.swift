import SwiftUI

struct JournalHomeTile: View {
    let coordinator: JournalCoordinator

    private var todayEntries: [JournalEntry] {
        (try? coordinator.fetchEntries(for: Date())) ?? []
    }

    private var myEntry: JournalEntry? {
        todayEntries.first { $0.authorUserID == coordinator.myUserID }
    }

    private var partnerEntry: JournalEntry? {
        todayEntries.first { $0.authorUserID != coordinator.myUserID }
    }

    private var myBodyPreview: String {
        guard let entry = myEntry else { return "" }
        let body = coordinator.decryptedBody(for: entry)
        let firstLine = body.components(separatedBy: "\n").first(where: { !$0.isEmpty }) ?? ""
        return firstLine
    }

    private var onThisDayPreview: String? {
        guard let entry = try? coordinator.onThisDayEntry(for: Date()) else { return nil }
        let body = coordinator.decryptedBody(for: entry)
        guard !body.isEmpty else { return nil }
        let prefix = String(body.prefix(40))
        return body.count > 40 ? prefix + "..." : prefix
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSpacing.xs) {
            HStack {
                Text("Journal")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                Spacer()
                if let entry = myEntry, let mood = entry.mood {
                    Text(mood.emoji)
                        .font(DType.subheadline)
                }
            }

            if !myBodyPreview.isEmpty {
                Text(myBodyPreview)
                    .font(DType.subheadline)
                    .foregroundStyle(DColor.Text.primary)
                    .lineLimit(2)
            } else {
                Text("No entry yet — tap to write")
                    .font(DType.subheadline)
                    .foregroundStyle(DColor.Brand.primary)
            }

            if let partner = partnerEntry {
                HStack(spacing: DSpacing.xs) {
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 6, height: 6)
                    Text("\(partner.authorName) also wrote today ✦")
                        .font(DType.caption)
                        .foregroundStyle(.blue)
                }
            }

            if let teaser = onThisDayPreview {
                Text("✦ 1 year ago: \(teaser)")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                    .lineLimit(1)
            }
        }
        .padding()
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: 16))
    }
}
