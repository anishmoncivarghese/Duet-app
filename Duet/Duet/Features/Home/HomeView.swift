import CoreLocation
import SwiftData
import SwiftUI

enum FeatureDestination: Hashable, Identifiable {
    case find
    case rules
    case plan
    case shopping
    case journal
    case expenses
    case periodTracker
    case health
    case calendar
    case ourStory

    var id: String {
        switch self {
        case .find:          "find"
        case .rules:         "rules"
        case .plan:          "plan"
        case .shopping:      "shopping"
        case .journal:       "journal"
        case .expenses:      "expenses"
        case .periodTracker: "periodTracker"
        case .health:        "health"
        case .calendar:      "calendar"
        case .ourStory:      "ourStory"
        }
    }
}

struct HomeView: View {
    @Environment(AppState.self) private var state
    @Environment(PairingCoordinator.self) private var coordinator
    @Environment(JournalCoordinator.self) private var journalCoordinator: JournalCoordinator?
    @Environment(FrictionCoordinator.self) private var frictionCoordinator: FrictionCoordinator?
    @Environment(CycleCoordinator.self) private var cycleCoordinator: CycleCoordinator?
    @Environment(StepCoordinator.self) private var stepCoordinator: StepCoordinator?
    @Environment(AppUpdateService.self) private var updateService
    @State private var pairingSheet = false
    @State private var findCoordinator = FindCoordinator()
    @State private var selectedFeature: FeatureDestination?
    @State private var carouselPage = 0
    @State private var showLocationPriming = false
    @Query private var allInstances: [ChoreInstance]
    @Query(filter: #Predicate<Chore> { $0.isActive }) private var activeChores: [Chore]
    @Query(sort: \CalendarEvent.startDate) private var allEvents: [CalendarEvent]
    @Query private var allExpenses: [Expense]
    @Query private var budgets: [HouseholdBudget]
    @Query private var shoppingLists: [ShoppingList]
    @Query private var shoppingItems: [ShoppingItem]

    private var uploadService: LocationUploadService { LocationUploadService.shared }

    private var hasCycleTile: Bool {
        guard let cyc = cycleCoordinator else { return false }
        return (cyc.mySettings()?.tracksOwnCycle == true) ||
               (!cyc.resolvedPartnerUserID.isEmpty && cyc.partnerSharingEnabled)
    }

    private var hasStepTile: Bool {
        guard let sc = stepCoordinator else { return false }
        return (sc.mySettings()?.stepCount ?? 0) > 0
    }

    private var tileCount: Int { 5 + updateOffset }   // Calendar, Expenses, Lists, Chores, Steps

    /// App Store "update available" info, when a newer version exists. Drives an
    /// optional first carousel card; nil (hidden) when up to date / offline / pre-launch.
    private var updateInfo: (version: String, notes: String?, url: URL?)? {
        if case .updateAvailable(let version, let notes, let url) = updateService.status {
            return (version, notes, url)
        }
        return nil
    }
    /// 1 when the update card occupies carousel page 0, else 0. Shifts the other tags.
    private var updateOffset: Int { updateInfo != nil ? 1 : 0 }

    // MARK: - Carousel card data (Calendar / Expenses / Lists / Chores / Steps)

    private var nextEvent: CalendarEvent? {
        UpcomingEventHelper.nextUpcomingEvent(in: allEvents)
    }
    private var calendarHeadline: String {
        (nextEvent?.title.isEmpty == false) ? nextEvent!.title : "No upcoming plans"
    }
    private var calendarDetail: String {
        guard let e = nextEvent else { return "Add an event together" }
        return e.startDate.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }

    private var currencySymbol: String {
        switch budgets.first?.currencyCode {
        case "USD": return "$"; case "EUR": return "€"; case "GBP": return "£"; default: return "₹"
        }
    }
    private var monthSpent: Double {
        let cal = Calendar.current
        let start = cal.date(from: cal.dateComponents([.year, .month], from: Date())) ?? Date()
        return allExpenses.filter { $0.date >= start }.reduce(0) { $0 + $1.amount }
    }
    private var expensesHeadline: String { "\(currencySymbol)\(Int(monthSpent))" }
    private var expensesDetail: String {
        if let limit = budgets.first?.totalMonthlyLimit, limit > 0 {
            return "of \(currencySymbol)\(Int(limit)) this month"
        }
        return "Spent this month"
    }

    private var activeList: ShoppingList? { shoppingLists.first { $0.statusRaw == "active" } }
    private var uncheckedItemCount: Int { shoppingItems.filter { !$0.isChecked }.count }
    private var listsHeadline: String {
        (activeList?.name.isEmpty == false) ? activeList!.name : "No active list"
    }
    private var listsDetail: String {
        activeList == nil ? "Start a shared list"
            : "\(uncheckedItemCount) item\(uncheckedItemCount == 1 ? "" : "s") to get"
    }

    private var choresHeadline: String {
        todayPendingCount > 0 ? "\(todayPendingCount) chore\(todayPendingCount == 1 ? "" : "s") today" : "All done 💛"
    }
    private var choresDetail: String {
        todayPendingCount > 0 ? "Tap to view today's plan" : "Nothing pending today"
    }

    private var myStepCount: Int { stepCoordinator?.mySettings()?.stepCount ?? 0 }
    private var myStepGoal: Int { stepCoordinator?.mySettings()?.stepGoal ?? 10_000 }
    private var stepsHeadline: String { "\(myStepCount) steps" }
    private var stepsDetail: String { "of \(myStepGoal) today" }

    private var todayPendingCount: Int {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        guard let utcToday = utcCal.date(from: comps) else { return 0 }
        // Guard against phantom instances from soft-deleted chores (isActive=false).
        // ChoreScheduler.run() cleans these up on foreground, but this prevents the
        // badge showing between launch and scheduler completion.
        let activeChoreIDs = Set(activeChores.map(\.id))
        return allInstances.filter {
            $0.dueDate == utcToday &&
            $0.completedAt == nil &&
            !$0.choreTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            activeChoreIDs.contains($0.choreId)
        }.count
    }

    private var features: [FeatureIconConfig] {
        let choreStatus = todayPendingCount > 0 ? "\(todayPendingCount) pending" : nil
        return [
            FeatureIconConfig(id: FeatureDestination.find.id, title: "Find",
                              systemImage: "location.fill", color: .blue, status: nil),
            FeatureIconConfig(id: FeatureDestination.rules.id, title: "Rules",
                              systemImage: "doc.text.fill", color: .purple, status: nil),
            FeatureIconConfig(id: FeatureDestination.plan.id, title: "Chores",
                              systemImage: "checkmark.circle.fill", color: .green, status: choreStatus),
            FeatureIconConfig(id: FeatureDestination.shopping.id, title: "Lists",
                              systemImage: "checklist", color: .orange, status: nil),
            FeatureIconConfig(id: FeatureDestination.journal.id, title: "Journal",
                              systemImage: "book.fill", color: .pink, status: nil),
            FeatureIconConfig(id: FeatureDestination.expenses.id, title: "Expenses",
                              systemImage: "creditcard.fill", color: .teal, status: nil),
            FeatureIconConfig(id: FeatureDestination.ourStory.id, title: "Friction",
                              systemImage: "bolt.heart.fill",
                              color: Color(red: 0.55, green: 0.45, blue: 0.85), status: nil),
            FeatureIconConfig(id: FeatureDestination.health.id, title: "Health",
                              systemImage: "figure.run", color: Color(red: 0.2, green: 0.7, blue: 0.4), status: nil),
            FeatureIconConfig(id: FeatureDestination.calendar.id, title: "Calendar",
                              systemImage: "calendar", color: .red, status: nil),
        ]
    }

    private var myName: String {
        guard let p = state.partnership else { return "You" }
        return (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? "You"
    }
    private var partnerName: String {
        guard let p = state.partnership else { return "Partner" }
        return (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
    }

    /// "❤️ You & <partner>" line under the Home title — confirms the pairing.
    private var pairingHeader: some View {
        HStack(spacing: 6) {
            Image(systemName: "heart.fill")
                .font(.caption)
                .foregroundStyle(DColor.Brand.primary)
            Text("You & \(partnerName)")
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
            Spacer()
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DSpacing.l) {
                    if state.shouldShowPairedUI { pairingHeader }
                    banner
                    summaryCarousel
                    FeatureIconGridSection(icons: features) { id in
                        switch id {
                        case FeatureDestination.find.id:          selectedFeature = .find
                        case FeatureDestination.rules.id:         selectedFeature = .rules
                        case FeatureDestination.plan.id:          selectedFeature = .plan
                        case FeatureDestination.shopping.id:      selectedFeature = .shopping
                        case FeatureDestination.journal.id:       selectedFeature = .journal
                        case FeatureDestination.expenses.id:      selectedFeature = .expenses
                        case FeatureDestination.ourStory.id:      selectedFeature = .ourStory
                        case FeatureDestination.health.id:        selectedFeature = .health
                        case FeatureDestination.calendar.id:      selectedFeature = .calendar
                        default: break
                        }
                    }
                    .padding(.top, DSpacing.m)
                }
                .padding(.horizontal, DSpacing.l)
            }
            .background(DColor.Surface.base)
            .navigationTitle("Home")
            .toolbar {
                if state.shouldShowPairedUI {
                    ToolbarItem(placement: .topBarTrailing) {
                        PartnerAvatarsView(myName: myName, partnerName: partnerName)
                    }
                }
            }
            .sheet(isPresented: $pairingSheet) { PairingFlowView() }
            .navigationDestination(item: $selectedFeature) { dest in
                switch dest {
                case .find:
                    FindView().environment(findCoordinator)
                case .rules:
                    RulesIndexView()
                case .plan:
                    ChoreListView()
                case .shopping:
                    ShoppingView()
                case .expenses:
                    ExpenseMonitorView()
                case .journal:
                    if journalCoordinator == nil && !state.shouldShowPairedUI {
                        PairingPromptView(
                            icon: "book.fill",
                            iconColor: .pink,
                            title: "Shared Journal",
                            description: "Write daily entries and read each other's — stay connected through each other's thoughts, even on busy days.",
                            partnerBenefit: "Both partners write their own entry; you can always read each other's"
                        )
                        .navigationTitle("Journal")
                        .navigationBarTitleDisplayMode(.inline)
                    } else if let jc = journalCoordinator {
                        JournalDayView(date: Date(), coordinator: jc)
                    } else {
                        PairedSyncingView()
                            .navigationTitle("Journal")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                case .periodTracker:
                    if cycleCoordinator == nil && !state.shouldShowPairedUI {
                        PairingPromptView(
                            icon: "heart.fill",
                            iconColor: Color(red: 0.9, green: 0.3, blue: 0.4),
                            title: "Period Tracker",
                            description: "Cycle tracking with meaningful partner awareness — encrypted, just for you two.",
                            partnerBenefit: "Your partner sees helpful context and care suggestions"
                        )
                        .navigationTitle("Period Tracker")
                        .navigationBarTitleDisplayMode(.inline)
                    } else if let cyc = cycleCoordinator {
                        let mine = cyc.mySettings()
                        if !(mine?.setupCompleted ?? false) {
                            CycleSetupView(coordinator: cyc) { selectedFeature = nil }
                                .navigationTitle("Period Tracker")
                        } else if mine?.tracksOwnCycle == true {
                            CycleCalendarView(coordinator: cyc)
                        } else {
                            CyclePartnerView(coordinator: cyc)
                        }
                    } else {
                        PairedSyncingView()
                            .navigationTitle("Period Tracker")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                case .health:
                    HealthView()
                case .ourStory:
                    if frictionCoordinator == nil && !state.shouldShowPairedUI {
                        PairingPromptView(
                            icon: "bolt.heart.fill",
                            iconColor: Color(red: 0.55, green: 0.45, blue: 0.85),
                            title: "Friction",
                            description: "Log the conflicts, write each of your sides, and see what you keep fighting about.",
                            partnerBenefit: "Both partners add their perspective; either can mark it resolved"
                        )
                        .navigationTitle("Friction")
                        .navigationBarTitleDisplayMode(.inline)
                    } else if let fc = frictionCoordinator {
                        FrictionListView(coordinator: fc)
                    } else {
                        PairedSyncingView()
                            .navigationTitle("Friction")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                case .calendar:
                    CalendarView()
                }
            }
            .task {
                if let p = state.partnership, p.pairingStatus == .active {
                    LocationUploadService.shared.setupIfNeeded(partnership: p)
                }
            }
        }
    }

    // MARK: - Summary Carousel

    private var summaryCarousel: some View {
        VStack(spacing: DSpacing.s) {
            TabView(selection: $carouselPage) {
                if let u = updateInfo {
                    UpdateAvailableHomeTile(version: u.version, notes: u.notes, url: u.url)
                        .padding(.horizontal, DSpacing.m)
                        .padding(.vertical, DSpacing.l)
                        .tag(0)
                }

                HomeCarouselCard(eyebrow: "Upcoming", headline: calendarHeadline, detail: calendarDetail,
                                 icon: "calendar", accent: .red) { selectedFeature = .calendar }
                    .tag(0 + updateOffset)

                HomeCarouselCard(eyebrow: "This month", headline: expensesHeadline, detail: expensesDetail,
                                 icon: "creditcard.fill", accent: .teal) { selectedFeature = .expenses }
                    .tag(1 + updateOffset)

                HomeCarouselCard(eyebrow: "Lists", headline: listsHeadline, detail: listsDetail,
                                 icon: "checklist", accent: .orange) { selectedFeature = .shopping }
                    .tag(2 + updateOffset)

                HomeCarouselCard(eyebrow: "Today", headline: choresHeadline, detail: choresDetail,
                                 icon: "checkmark.circle.fill", accent: .green) { selectedFeature = .plan }
                    .tag(3 + updateOffset)

                HomeCarouselCard(eyebrow: "Steps", headline: stepsHeadline, detail: stepsDetail,
                                 icon: "figure.walk", accent: Color(red: 0.2, green: 0.7, blue: 0.4)) { selectedFeature = .health }
                    .tag(4 + updateOffset)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            // 150 card + 16pt vertical inset top & bottom (DSpacing.l) so the card's
            // shadow isn't clipped by the page edge.
            .frame(height: 182)   // taller, premium hero-format cards
            // When the update card appears/disappears the tags renumber; reset to
            // page 0 so the selection never points past the end.
            .onChange(of: updateOffset) { _, _ in carouselPage = 0 }

            // Dots rendered OUTSIDE the card so they never overlap
            HStack(spacing: 6) {
                ForEach(0..<tileCount, id: \.self) { idx in
                    Circle()
                        .fill(idx == carouselPage ? DColor.Brand.primary : DColor.Border.subtle)
                        .frame(width: idx == carouselPage ? 8 : 6,
                               height: idx == carouselPage ? 8 : 6)
                        .animation(.easeInOut(duration: 0.2), value: carouselPage)
                }
            }
        }
    }

    // MARK: - Coming Soon

    private func comingSoonView(icon: String, title: String, message: String) -> some View {
        VStack(spacing: DSpacing.l) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundStyle(DColor.Text.secondary)
            Text(title)
                .font(DType.headline)
                .foregroundStyle(DColor.Text.primary)
            Text(message)
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
                .multilineTextAlignment(.center)
            Text("Coming in a future update")
                .font(DType.caption)
                .fontWeight(.semibold)
                .foregroundStyle(DColor.Brand.primary)
                .padding(.horizontal, DSpacing.l)
                .padding(.vertical, DSpacing.s)
                .background(DColor.Brand.primary.opacity(0.12), in: Capsule())
            Spacer()
        }
        .padding(.horizontal, DSpacing.xl)
        .background(DColor.Surface.base)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Banner

    @ViewBuilder
    private var banner: some View {
        if case .inviting = coordinator.phase {
            Card {
                HStack {
                    Text("Waiting for your partner to accept…")
                        .font(DType.headline).foregroundStyle(DColor.Text.primary)
                    Spacer()
                    Button("Cancel") { Task { await coordinator.cancel() } }
                        .foregroundStyle(DColor.Semantic.error)
                }
            }
        } else if state.isSolo && !state.hasDismissedPairingBanner {
            PairBanner(
                onTap: { pairingSheet = true },
                onDismiss: { state.hasDismissedPairingBanner = true }
            )
        } else if !state.isSolo && uploadService.authStatus == .notDetermined {
            locationConsentBanner
        }
    }

    private var locationConsentBanner: some View {
        Card {
            VStack(alignment: .leading, spacing: DSpacing.s) {
                HStack(spacing: DSpacing.s) {
                    Image(systemName: "location.fill")
                        .foregroundStyle(.blue)
                    Text("Share your location with your partner")
                        .font(DType.headline)
                        .foregroundStyle(DColor.Text.primary)
                }
                Text("Lets you find each other on a map. Tap Find for details, or set it up here.")
                    .font(DType.subheadline)
                    .foregroundStyle(DColor.Text.secondary)
                Button("Continue") {
                    showLocationPriming = true
                }
                .font(DType.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.blue)
            }
        }
        // Explain WHY before iOS shows the system "Always" prompt — clearer for the
        // user and the standard justification reviewers expect for background location.
        .alert("Share your location with your partner?", isPresented: $showLocationPriming) {
            Button("Continue") { uploadService.requestAlwaysAuthorization() }
        } message: {
            Text("MyDuet shows you and your partner each other's location in real time — including in the background, when the app is closed — so you can always find each other. It's shared only with your partner through your iCloud, never with us.\n\niOS will now ask for \"Always Allow\".")
        }
    }
}
