import SwiftData
import SwiftUI

struct ThreadListRow: Identifiable, Hashable {
    enum Kind: Hashable { case standalone, memory(UUID) }
    let id: UUID
    /// The owning Thread's id — used for active-row highlighting and selection.
    let threadID: UUID
    let kind: Kind
    let title: String
    let emoji: String
    let lastActivity: Date
    let messagePreview: String

    static func compose(
        standalone: Thread,
        memories: [(Memory, Thread)],
        standalonePreview: String = "",
        memoryPreviews: [UUID: String] = [:]
    ) -> [ThreadListRow] {
        var rows: [ThreadListRow] = [
            ThreadListRow(
                id: standalone.id, threadID: standalone.id, kind: .standalone,
                title: "Just Chat", emoji: "💬",
                lastActivity: standalone.lastActivity,
                messagePreview: standalonePreview
            )
        ]
        rows.append(contentsOf: memoryRows(memories, memoryPreviews: memoryPreviews))
        return rows
    }

    /// Just the memory rows (sorted, newest first) — used for the Archived list,
    /// which has no Just Chat entry.
    static func memoryRows(
        _ memories: [(Memory, Thread)],
        memoryPreviews: [UUID: String] = [:]
    ) -> [ThreadListRow] {
        memories.map { mem, t in
            ThreadListRow(
                id: mem.id, threadID: t.id, kind: .memory(mem.id),
                title: mem.title.isEmpty ? "Memory" : mem.title,
                emoji: mem.emoji.isEmpty ? "💭" : mem.emoji,
                lastActivity: t.lastActivity,
                messagePreview: memoryPreviews[mem.id] ?? ""
            )
        }
        .sorted { $0.lastActivity > $1.lastActivity }
    }
}

struct ThreadListView: View {
    let rows: [ThreadListRow]
    /// The currently-open thread, highlighted in the list.
    var activeThreadID: UUID?  = nil
    let onSelect: (ThreadListRow) -> Void

    var body: some View {
        List(rows) { row in
            Button { onSelect(row) } label: {
                ThreadRow(row: row)
                    .contentShape(Rectangle())   // make the WHOLE row tappable
            }
            .buttonStyle(.plain)
            .listRowBackground(row.threadID == activeThreadID
                ? DColor.Brand.accent.opacity(0.10)
                : Color.clear)
        }
        .listStyle(.plain)
    }
}
