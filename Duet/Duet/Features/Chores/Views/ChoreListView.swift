// Duet/Duet/Features/Chores/Views/ChoreListView.swift
import SwiftUI
import SwiftData

enum ChoreFilter: String, CaseIterable {
    case all = "All"
    case mine = "Mine"
    case partner = "Partner's"
}

struct ChoreListView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppState.self) private var appState
    @Environment(ChoresCoordinator.self) private var choresCoordinator: ChoresCoordinator?
    @Query private var allInstances: [ChoreInstance]
    @Query(sort: \PointsLedgerEntry.earnedAt, order: .reverse) private var allEntries: [PointsLedgerEntry]

    @State private var filter = ChoreFilter.all
    @State private var selectedDate: Date = Date()
    @State private var showCreateSheet = false
    @State private var showManageSheet = false
    @State private var showOverdueSheet = false
    @State private var editingChore: Chore? = nil
    @State private var actionInstance: ChoreInstance? = nil

    private var iAmPartnerA: Bool { appState.partnership?.iAmPartnerA ?? true }
    private var myName: String {
        guard let p = appState.partnership else { return "You" }
        return (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? "You"
    }
    private var partnerName: String {
        guard let p = appState.partnership else { return "Partner" }
        return (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
    }

    private var todayInstances: [ChoreInstance] {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: selectedDate)
        guard let utcToday = utcCal.date(from: comps) else { return [] }
        return allInstances.filter {
            $0.dueDate == utcToday && !$0.choreTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private var filtered: [ChoreInstance] {
        switch filter {
        case .all: return todayInstances
        case .mine: return todayInstances.filter { $0.assignedToPartnerA == iAmPartnerA }
        case .partner: return todayInstances.filter { $0.assignedToPartnerA != iAmPartnerA }
        }
    }

    /// True when any incomplete chore from the last 7 days exists (either partner's) —
    /// drives the orange warning badge in the toolbar. The list itself lives in
    /// OverdueChoresSheet; no inline strip (it ate too much of the screen).
    private var hasOverdue: Bool {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        guard let todayUTC = utcCal.date(from: comps),
              let cutoff = utcCal.date(byAdding: .day, value: -7, to: todayUTC) else { return false }
        return allInstances.contains {
            $0.dueDate < todayUTC && $0.dueDate >= cutoff && $0.completedAt == nil &&
            !$0.choreTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private var grouped: [(ChoreTimeOfDay, [ChoreInstance])] {
        let order: [ChoreTimeOfDay] = [.morning, .afternoon, .evening, .anytime]
        return order.compactMap { tod in
            let items = filtered.filter { $0.timeOfDay == tod }   // uses denormalized field on ChoreInstance
            return items.isEmpty ? nil : (tod, items)
        }
    }

    private var myMonthPoints: Int {
        let key = PointsLedgerEntry.currentMonthKey()
        return allEntries
            // Chores-only: this bar lives on the Chores screen, so exclude points
            // earned elsewhere (steps/journal). Chore entries carry a choreInstanceId.
            .filter { $0.monthKey == key && $0.earnedByPartnerA == iAmPartnerA && $0.choreInstanceId != nil }
            .reduce(0) { $0 + $1.points }
    }

    private var partnerMonthPoints: Int {
        let key = PointsLedgerEntry.currentMonthKey()
        return allEntries
            .filter { $0.monthKey == key && $0.earnedByPartnerA != iAmPartnerA && $0.choreInstanceId != nil }
            .reduce(0) { $0 + $1.points }
    }

    var body: some View {
        NavigationStack {
            if appState.partnership == nil {
                PairingPromptView(
                    icon: "checkmark.circle.fill",
                    iconColor: .green,
                    title: "Shared Chores",
                    description: "Split household tasks fairly and track who does what — no more 'I thought you were doing it'. Earn points together when you complete tasks.",
                    partnerBenefit: "Tasks are assigned to you or your partner, with completion tracking"
                )
                .navigationTitle("Chores")
                .navigationBarTitleDisplayMode(.large)
            } else {
            VStack(spacing: 0) {
                filterBar
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: DSpacing.l) {
                        if appState.isSolo { soloPointsCard } else { standingsCard }
                        if filtered.isEmpty {
                            emptyState
                        } else {
                            ForEach(grouped, id: \.0) { tod, instances in
                                sectionCard(tod: tod, instances: instances)
                            }
                        }
                    }
                    .padding(.horizontal, DSpacing.l)
                    .padding(.vertical, DSpacing.m)
                }
            }
            .background(DColor.Surface.base)
            .navigationTitle("Chores")
            .toolbar {
                if hasOverdue {
                    ToolbarItem(placement: .primaryAction) {
                        Button { showOverdueSheet = true } label: {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        }
                        .accessibilityLabel("Overdue chores")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { showCreateSheet = true } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { showManageSheet = true } label: {
                        Image(systemName: "pencil")
                    }
                    .accessibilityLabel("Manage chores")
                }
            }
            .sheet(isPresented: $showCreateSheet) {
                CreateChoreSheet()
            }
            .sheet(isPresented: $showManageSheet) {
                ManageChoresSheet()
            }
            .sheet(isPresented: $showOverdueSheet) {
                OverdueChoresSheet()
            }
            .sheet(item: $editingChore) { chore in
                CreateChoreSheet(editingChore: chore)
            }
            .sheet(item: $actionInstance) { instance in
                ChoreActionSheet(
                    instance: instance,
                    iAmPartnerA: iAmPartnerA,
                    partnerName: partnerName
                )
            }
            .task {
                // Pull partner changes from the shared zone on open (not just on app launch).
                await choresCoordinator?.handleIncomingZoneChange()
                // One-time cleanup: delete any ChoreInstance records with empty titles.
                // These are ghost records created by accidental saves during development.
                let ghosts = allInstances.filter {
                    $0.choreTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                ghosts.forEach { context.delete($0) }
            }
            }   // end else (non-solo)
        }
    }

    private var filterBar: some View {
        VStack(spacing: DSpacing.s) {
            // Date row with navigation chevrons
            HStack(spacing: DSpacing.l) {
                Button {
                    selectedDate = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DColor.Brand.primary)
                }
                Spacer()
                VStack(spacing: 2) {
                    Text(selectedDate, style: .date)
                        .font(DType.subheadline.weight(.semibold))
                        .foregroundStyle(DColor.Text.primary)
                    if Calendar.current.isDateInToday(selectedDate) {
                        Text("Today")
                            .font(DType.caption)
                            .foregroundStyle(DColor.Brand.primary)
                    }
                }
                Spacer()
                Button {
                    selectedDate = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) ?? selectedDate
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DColor.Brand.primary)
                }
            }
            // Filter toggle below date (solo: everything is "mine" — hide it)
            if !appState.isSolo {
                Picker("Filter", selection: $filter) {
                    ForEach(ChoreFilter.allCases, id: \.rawValue) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .padding(.horizontal, DSpacing.l)
        .padding(.vertical, DSpacing.m)
    }

    /// Solo variant of the standings card: just my monthly points + a gentle pair nudge.
    private var soloPointsCard: some View {
        Card {
            HStack(spacing: DSpacing.m) {
                InitialsAvatarView(name: myName, size: 40, tint: .blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("You · this month").font(DType.caption).foregroundStyle(DColor.Text.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(myMonthPoints)").font(DType.title3).fontWeight(.bold)
                            .foregroundStyle(DColor.Text.primary)
                        Text("pts").font(DType.caption).foregroundStyle(DColor.Text.secondary)
                    }
                }
                Spacer()
                Text("Pair to compete together")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    /// Top standings card — You vs partner monthly chore points + a balance bar.
    private var standingsCard: some View {
        Card {
            VStack(spacing: DSpacing.m) {
                HStack {
                    HStack(spacing: DSpacing.s) {
                        InitialsAvatarView(name: myName, size: 40, tint: .blue)
                        scoreLabel("You", myMonthPoints, alignment: .leading)
                    }
                    Spacer()
                    Image(systemName: "trophy.fill")
                        .foregroundStyle(DColor.Text.secondary.opacity(0.7))
                    Spacer()
                    HStack(spacing: DSpacing.s) {
                        scoreLabel(partnerName, partnerMonthPoints, alignment: .trailing)
                        InitialsAvatarView(name: partnerName, size: 40, tint: .purple)
                    }
                }
                balanceBar
            }
        }
    }

    private func scoreLabel(_ name: String, _ pts: Int, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(name).font(DType.caption).foregroundStyle(DColor.Text.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(pts)").font(DType.title3).fontWeight(.bold).foregroundStyle(DColor.Text.primary)
                Text("pts").font(DType.caption).foregroundStyle(DColor.Text.secondary)
            }
        }
    }

    private var balanceBar: some View {
        let total = max(myMonthPoints + partnerMonthPoints, 1)
        let myFraction = Double(myMonthPoints) / Double(total)
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(DColor.Surface.elevated).frame(height: 7)
                Capsule()
                    .fill(LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing))
                    .frame(width: geo.size.width * myFraction, height: 7)
            }
        }
        .frame(height: 7)
    }

    /// One elevated card per time-of-day section, with an icon header above it.
    private func sectionCard(tod: ChoreTimeOfDay, instances: [ChoreInstance]) -> some View {
        VStack(alignment: .leading, spacing: DSpacing.s) {
            HStack(spacing: 6) {
                Image(systemName: tod.iconName).font(.caption)
                Text(tod.displayName.uppercased()).font(.caption2).fontWeight(.bold)
            }
            .foregroundStyle(DColor.Text.secondary)
            .padding(.leading, 4)

            VStack(spacing: 0) {
                ForEach(Array(instances.enumerated()), id: \.element.id) { index, instance in
                    ChoreRowView(instance: instance, iAmPartnerA: iAmPartnerA, myName: myName, partnerName: partnerName) {
                        actionInstance = instance
                    }
                    if index < instances.count - 1 {
                        Divider().padding(.leading, 50)
                    }
                }
            }
            .background(DColor.Surface.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(DColor.Border.subtle, lineWidth: 1)
            )
            .dShadow(DShadow.medium)
        }
    }

    private var emptyState: some View {
        EmptyStateView(
            systemImage: "checkmark.circle",
            title: filtered.isEmpty && filter == .all ? "No chores yet" : "Nothing here",
            message: filter == .all ? "Tap + to add your first chore" : "No chores assigned",
            primaryCTA: filter == .all ? ("Add chore", { showCreateSheet = true }) : nil
        )
        .frame(maxWidth: .infinity, minHeight: 280)
    }
}
