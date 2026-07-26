import SwiftData
import SwiftUI

struct ThreadView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(MessagingCoordinator.self) private var coordinator: MessagingCoordinator?
    let threadID: UUID
    @Query private var allMessages: [Message]
    @Query private var threadQuery: [Thread]
    @State private var composerText: String = ""
    @State private var sendError: String?
    @State private var showDeleteConfirm = false
    @State private var isArchived = false
    /// Mirrors ThreadsTabView's active-thread storage so archiving can return to Just Chat.
    @AppStorage("com.anishvarghese.Duet.activeThreadID") private var activeThreadIDString: String = ""

    init(threadID: UUID) {
        self.threadID = threadID
        _allMessages = Query(
            filter: #Predicate<Message> { $0.threadID == threadID },
            sort: \Message.sentAt, order: .forward
        )
        _threadQuery = Query(filter: #Predicate<Thread> { $0.id == threadID })
    }

    private var thread: Thread? { threadQuery.first }

    var body: some View {
        Group {
            if let thread {
                VStack(spacing: 0) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: DSpacing.s) {
                                ForEach(allMessages, id: \.id) { msg in
                                    MessageBubbleView(message: msg)
                                        .id(msg.id)
                                }
                            }
                            .padding()
                        }
                        .scrollDismissesKeyboard(.interactively)
                        .background(DColor.Surface.card)
                        .overlay {
                            if allMessages.isEmpty {
                                ContentUnavailableView(
                                    "No messages yet",
                                    systemImage: "bubble.left",
                                    description: Text("Send the first message below.")
                                )
                            }
                        }
                        .onChange(of: allMessages.count) {
                            if let last = allMessages.last {
                                withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                            }
                        }
                    }
                    ComposerView(
                        text: $composerText,
                        thread: thread,
                        onSendText: { text in
                            Task {
                                do {
                                    try await coordinator?.sendText(text, to: thread)
                                } catch MessagingCoordinatorError.partnerKeyUnavailable {
                                    sendError = "Partner key not yet available — try again in a moment."
                                } catch {
                                    // String(describing:) shows the full error type + associated values
                                    // (e.g. MessagingGatewayError.wrapped(code: .zoneNotFound, ...))
                                    // which is needed to diagnose the actual CloudKit failure.
                                    sendError = "Couldn't send: \(String(describing: error))"
                                }
                            }
                            composerText = ""
                        }
                    )
                }
                .navigationTitle(threadTitle(for: thread))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    // Just Chat can't be archived or deleted; every memory thread can.
                    if thread.parentKindRaw != ThreadParentKind.standalone.rawValue {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                toggleArchive()
                            } label: {
                                Image(systemName: isArchived ? "tray.and.arrow.up" : "archivebox")
                            }
                            .accessibilityLabel(isArchived ? "Unarchive thread" : "Archive thread")
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(role: .destructive) {
                                showDeleteConfirm = true
                            } label: {
                                Image(systemName: "trash")
                            }
                            .accessibilityLabel("Delete thread")
                            .disabled(coordinator == nil)
                        }
                    }
                }
                .onAppear { isArchived = ThreadArchiveState.isArchived(threadID) }
                .alert("Delete this thread?", isPresented: $showDeleteConfirm) {
                    Button("Delete", role: .destructive) {
                        Task { try? await coordinator?.deleteThread(thread) }
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This conversation and all its messages will be permanently deleted for both of you. This can't be undone.")
                }
                .task {
                    guard let coordinator else { return }
                    ThreadReadState.markRead(threadID)
                    await coordinator.handleIncomingZoneChange()
                    // Poll while thread is visible — silent pushes are not reliably delivered
                    // to foreground apps, so we can't rely on push-driven handleIncomingZoneChange
                    // alone. Task is cancelled automatically when the view disappears.
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(4))
                        await coordinator.handleIncomingZoneChange()
                    }
                }
                .alert("Send failed", isPresented: Binding(
                    get: { sendError != nil },
                    set: { if !$0 { sendError = nil } }
                )) {
                    Button("OK") {}
                } message: {
                    Text(sendError ?? "")
                }
            } else {
                ProgressView("Loading…")
                    .navigationTitle("Loading…")
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func toggleArchive() {
        let nowArchived = !isArchived
        ThreadArchiveState.setArchived(threadID, nowArchived)
        isArchived = nowArchived
        // Archiving files the thread away → drop back to Just Chat. Unarchiving stays put.
        if nowArchived { activeThreadIDString = "" }
    }

    private func threadTitle(for thread: Thread) -> String {
        switch ThreadParent(kind: thread.parentKindRaw, id: thread.parentID) {
        case .standalone: return "Just Chat"
        case .memory(let id):
            let descriptor = FetchDescriptor<Memory>(predicate: #Predicate { $0.id == id })
            return (try? modelContext.fetch(descriptor).first?.title) ?? "Memory"
        case .rule(let id):
            let descriptor = FetchDescriptor<Rule>(predicate: #Predicate { $0.id == id })
            if let rule = try? modelContext.fetch(descriptor).first,
               let tag = RuleTag(rawValue: rule.tagRaw) {
                return "\(tag.displayName) rule"
            }
            return "Rule"
        }
    }
}
