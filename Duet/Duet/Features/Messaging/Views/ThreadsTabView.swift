import SwiftData
import SwiftUI

struct ThreadsTabView: View {
    @Environment(MessagingCoordinator.self) private var coordinator: MessagingCoordinator?
    @Environment(AppState.self) private var appState
    @Query private var allThreads: [Thread]

    /// Persists the last active thread ID across launches. Empty string = Just Chat.
    @AppStorage("com.anishvarghese.Duet.activeThreadID")
    private var activeThreadIDString: String = ""

    @State private var showingSwitcher = false

    var body: some View {
        NavigationStack {
            Group {
                if let threadID = resolvedThreadID {
                    ThreadView(threadID: threadID)
                } else if appState.isSolo {
                    PairingPromptView(
                        icon: "bubble.left.and.bubble.right.fill",
                        iconColor: DColor.Brand.primary,
                        title: "Private Chat",
                        description: "End-to-end encrypted messages, voice notes, and photos — just between the two of you. Pair to start chatting.",
                        partnerBenefit: "Messages sync instantly with notifications on both phones"
                    )
                    .navigationTitle("Chat")
                    .navigationBarTitleDisplayMode(.inline)
                } else {
                    ProgressView("Opening chat…")
                        .navigationTitle("Chat")
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingSwitcher = true } label: {
                        Image(systemName: "bubble.left.and.bubble.right")
                    }
                    .disabled(coordinator == nil)
                }
            }
        }
        .sheet(isPresented: $showingSwitcher) {
            ThreadSwitcherSheet(
                activeThreadID: resolvedThreadID,
                onSelect: { threadID in
                    activeThreadIDString = threadID?.uuidString ?? ""
                }
            )
            .presentationDetents([.medium, .large])
        }
        .task {
            guard let coordinator else { return }
            try? await coordinator.loadStandaloneThread()
            await coordinator.handleIncomingZoneChange()
        }
        .onChange(of: coordinator == nil) { _, isNil in
            guard !isNil, let coordinator else { return }
            Task {
                try? await coordinator.loadStandaloneThread()
                // Fetch any messages that arrived while the coordinator was nil
                // (ThreadsTabView.task exits early when coordinator is nil on launch).
                await coordinator.handleIncomingZoneChange()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .duetOpenThread)) { note in
            guard let threadID = note.object as? UUID else { return }
            activeThreadIDString = threadID.uuidString
        }
    }

    /// Resolves the stored thread ID to a known local thread.
    /// Falls back to the standalone thread (Just Chat) if the stored ID is missing or not yet synced.
    private var resolvedThreadID: UUID? {
        if !activeThreadIDString.isEmpty,
           let id = UUID(uuidString: activeThreadIDString),
           allThreads.contains(where: { $0.id == id }) {
            return id
        }
        let raw = ThreadParentKind.standalone.rawValue
        return allThreads.first(where: { $0.parentKindRaw == raw })?.id
    }
}

#Preview { ThreadsTabView() }
