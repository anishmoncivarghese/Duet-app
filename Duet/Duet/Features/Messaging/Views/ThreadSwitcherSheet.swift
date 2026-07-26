import SwiftData
import SwiftUI

struct ThreadSwitcherSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(MessagingCoordinator.self) private var coordinator: MessagingCoordinator?

    @Query(sort: \Memory.createdAt, order: .reverse) private var memories: [Memory]
    @Query private var allMessages: [Message]
    @Query private var allThreads: [Thread]

    var activeThreadID: UUID?
    var onSelect: (UUID?) -> Void

    @State private var showingNewMemory = false
    @State private var showArchived = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Filter", selection: $showArchived) {
                    Text("Active").tag(false)
                    Text("Archived").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal).padding(.vertical, 8)

                if showArchived && rows.isEmpty {
                    ContentUnavailableView(
                        "No archived threads",
                        systemImage: "archivebox",
                        description: Text("Archive a thread from its chat to tuck it away here.")
                    )
                    .frame(maxHeight: .infinity)
                } else {
                    ThreadListView(rows: rows, activeThreadID: activeThreadID) { row in
                        switch row.kind {
                        case .standalone:
                            onSelect(nil)
                        case .memory:
                            // Row carries the THREAD id, which the active-thread state is keyed by.
                            onSelect(row.threadID)
                        }
                        dismiss()
                    }
                }

                if !showArchived {
                    Divider()
                    Button {
                        showingNewMemory = true
                    } label: {
                        Label("New Memory", systemImage: "plus")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .foregroundStyle(DColor.Brand.accent)
                    }
                }
            }
            .navigationTitle("Switch Thread")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showingNewMemory) {
                NewMemorySheet { mem in
                    if let thread = mem.thread {
                        onSelect(thread.id)
                        dismiss()
                    }
                }
            }
        }
    }

    // MARK: - Computed helpers

    private var standaloneThread: Thread? {
        let raw = ThreadParentKind.standalone.rawValue
        return allThreads.first(where: { $0.parentKindRaw == raw })
    }

    private var memoryPairs: [(Memory, Thread)] {
        memories.compactMap { mem in
            guard let t = mem.thread else { return nil }
            return (mem, t)
        }
    }

    private var rows: [ThreadListRow] {
        guard let standalone = standaloneThread else { return [] }
        // Split memory threads by per-device archive state.
        let visiblePairs = memoryPairs.filter {
            ThreadArchiveState.isArchived($0.1.id) == showArchived
        }
        let previews = Dictionary(uniqueKeysWithValues: visiblePairs.compactMap { mem, thread -> (UUID, String)? in
            guard let preview = coordinator?.lastMessagePreview(for: thread) else { return nil }
            return (mem.id, preview)
        })
        if showArchived {
            // Archived list — memory threads only, no Just Chat.
            return ThreadListRow.memoryRows(visiblePairs, memoryPreviews: previews)
        }
        let standalonePreview = coordinator?.lastMessagePreview(for: standalone) ?? ""
        return ThreadListRow.compose(
            standalone: standalone,
            memories: visiblePairs,
            standalonePreview: standalonePreview,
            memoryPreviews: previews
        )
    }
}
