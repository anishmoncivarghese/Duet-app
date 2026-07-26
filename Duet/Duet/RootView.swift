import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var state
    @Environment(PairingCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        ZStack {
            DColor.Surface.base.ignoresSafeArea()
            switch state.route {
            case .onboarding:
                OnboardingView(onFinish: {
                    state.hasCompletedOnboarding = true
                })
            case .iCloudGate(let readiness):
                ICloudGateView(readiness: readiness) {
                    Task { await state.iCloud.refresh() }
                }
            case .bootstrapping:
                ProgressView()
                    .task {
                        AppState.ensurePartnership(in: modelContext, displayName: state.displayName)
                        state.partnership = try? modelContext.fetch(FetchDescriptor<Partnership>()).first
                    }
            case .tabs:
                RootTabView()
            }
        }
        .task {
            await state.iCloud.refresh()
            if state.partnership == nil {
                state.partnership = try? modelContext.fetch(FetchDescriptor<Partnership>()).first
            }
        }
        // Re-point the shared partnership the moment pairing completes, so every
        // tab reflects the active status + names immediately. Pairing initiated
        // from the You tab (not onboarding) otherwise leaves `state.partnership`
        // pointing at the stale solo row until the next launch re-fetches it via
        // `.task` above — the "paired but tabs still say unpaired until restart"
        // bug. Mirrors OnboardingView's own `onChange(of: coordinator.phase)`.
        .onChange(of: coordinator.phase) { _, newPhase in
            if case .paired = newPhase {
                let all = (try? modelContext.fetch(FetchDescriptor<Partnership>())) ?? []
                state.partnership = all.first { $0.pairingStatus == .active } ?? all.first
            }
        }
    }
}

private struct RootTabView: View {
    @Query(sort: \Message.sentAt, order: .reverse) private var allMessages: [Message]
    @AppStorage("com.anishvarghese.Duet.lastSeenMessageCount") private var lastSeenCount: Int = 0
    @State private var selectedTab: Int = 0

    private var unreadCount: Int {
        max(0, allMessages.count - lastSeenCount)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView().tabItem { Label("Home", systemImage: "house") }.tag(0)
            PlanView().tabItem { Label("Plan", systemImage: "calendar") }.tag(1)
            ThreadsTabView()
                .tabItem { Label("Threads", systemImage: "bubble.left.and.bubble.right.fill") }
                .badge(unreadCount > 0 ? unreadCount : 0)
                .tag(2)
            RewardsView().tabItem { Label("Rewards", systemImage: "gift") }.tag(3)
            YouView().tabItem { Label("You", systemImage: "person.crop.circle") }.tag(4)
        }
        .tint(DColor.Brand.primary)
        .onChange(of: selectedTab) { _, tab in if tab == 2 { lastSeenCount = allMessages.count } }
        .onReceive(NotificationCenter.default.publisher(for: .duetOpenRule)) { _ in
            selectedTab = 4
        }
    }
}
