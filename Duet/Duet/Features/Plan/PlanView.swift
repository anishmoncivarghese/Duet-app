import SwiftData
import SwiftUI

struct PlanView: View {
    @Environment(AppState.self) private var appState
    @Environment(ChoresCoordinator.self) private var choresCoordinator: ChoresCoordinator?
    @Environment(ShoppingCoordinator.self) private var shoppingCoordinator: ShoppingCoordinator?

    @Query private var allInstances: [ChoreInstance]
    @Query private var allEvents: [CalendarEvent]
    @Query(filter: #Predicate<ShoppingList> { $0.statusRaw == "active" })
    private var activeLists: [ShoppingList]
    @Query(filter: #Predicate<ShoppingItem> { $0.checkedAt == nil })
    private var uncheckedItems: [ShoppingItem]

    @State private var selectedDate: Date = Date()
    @State private var actionInstance: ChoreInstance?
    @State private var showCreateChore = false

    private let calendar = Calendar.current

    private var iAmPartnerA: Bool { appState.partnership?.iAmPartnerA ?? true }
    private var partnerName: String {
        guard let p = appState.partnership else { return "Partner" }
        return (p.iAmPartnerA ? p.partnerBDisplayName : p.partnerADisplayName) ?? "Partner"
    }
    private var myName: String {
        guard let p = appState.partnership else { return "You" }
        return (p.iAmPartnerA ? p.partnerADisplayName : p.partnerBDisplayName) ?? "You"
    }

    // MARK: - Computed data

    private var choreInstances: [ChoreInstance] {
        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(identifier: "UTC")!
        let comps = calendar.dateComponents([.year, .month, .day], from: selectedDate)
        guard let utcDay = utcCal.date(from: comps) else { return [] }
        return allInstances.filter {
            $0.dueDate == utcDay && !$0.choreTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    private var dayEvents: [CalendarEvent] {
        allEvents.filter { event in
            if event.repeatsYearly {
                let ec = calendar.dateComponents([.month, .day], from: event.startDate)
                let dc = calendar.dateComponents([.month, .day], from: selectedDate)
                return ec.month == dc.month && ec.day == dc.day
            }
            return calendar.isDate(event.startDate, inSameDayAs: selectedDate)
        }.sorted { $0.startDate < $1.startDate }
    }

    private var activeList: ShoppingList? { activeLists.first }
    private var pendingShoppingItems: [ShoppingItem] {
        guard let list = activeList else { return [] }
        let id = list.id
        return uncheckedItems.filter { $0.listID == id }.prefix(3).map { $0 }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                dateNavigator
                Divider()
                ScrollView {
                    VStack(spacing: DSpacing.m) {
                        choresSectionCard
                        calendarSectionCard
                        shoppingSectionCard
                    }
                    .padding(.horizontal, DSpacing.l)
                    .padding(.vertical, DSpacing.m)
                }
                .background(DColor.Surface.base)
            }
            .background(DColor.Surface.base)
            .navigationTitle("Plan")
            .navigationBarTitleDisplayMode(.large)
            // No "+" toolbar button here — adding a chore is chore-specific, so the
            // global add lives on the Chores screen. The Plan overview still offers
            // the inline "Add" in the Chores section (sectionEmpty), which presents
            // the same CreateChoreSheet below.
            .sheet(isPresented: $showCreateChore) { CreateChoreSheet() }
            .sheet(item: $actionInstance) { instance in
                ChoreActionSheet(instance: instance, iAmPartnerA: iAmPartnerA, partnerName: partnerName)
            }
        }
    }

    // MARK: - Date Navigator

    private var dateNavigator: some View {
        HStack(spacing: DSpacing.l) {
            Button {
                selectedDate = calendar.date(byAdding: .day, value: -1, to: selectedDate) ?? selectedDate
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DColor.Brand.primary)
            }
            Spacer()
            VStack(spacing: 2) {
                Text(selectedDate, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(DType.subheadline.weight(.semibold))
                    .foregroundStyle(DColor.Text.primary)
                if calendar.isDateInToday(selectedDate) {
                    Text("Today")
                        .font(DType.caption)
                        .foregroundStyle(DColor.Brand.primary)
                } else if calendar.isDateInTomorrow(selectedDate) {
                    Text("Tomorrow")
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                } else if calendar.isDateInYesterday(selectedDate) {
                    Text("Yesterday")
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                }
            }
            Spacer()
            Button {
                selectedDate = calendar.date(byAdding: .day, value: 1, to: selectedDate) ?? selectedDate
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DColor.Brand.primary)
            }
        }
        .padding(.horizontal, DSpacing.l)
        .padding(.vertical, DSpacing.m)
    }

    // MARK: - Chores Section

    private var choresSectionCard: some View {
        VStack(spacing: 0) {
            sectionHeader(icon: "checkmark.circle.fill", title: "Chores",
                          color: .green, count: choreInstances.count,
                          pendingCount: choreInstances.filter { $0.completedAt == nil }.count)
            if choreInstances.isEmpty {
                sectionEmpty("No chores scheduled") { showCreateChore = true }
            } else {
                ForEach(choreInstances) { instance in
                    choreRow(instance)
                    if instance.id != choreInstances.last?.id {
                        Divider().padding(.leading, 48)
                    }
                }
            }
        }
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(DColor.Border.subtle, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .dShadow(DShadow.medium)
    }

    private func choreRow(_ instance: ChoreInstance) -> some View {
        let mine = instance.assignedToPartnerA == iAmPartnerA
        let who = mine ? myName : partnerName
        let tint: Color = mine ? .blue : .purple
        return Button { actionInstance = instance } label: {
            HStack(spacing: DSpacing.m) {
                ZStack {
                    Circle()
                        .stroke(instance.completedAt != nil ? Color.green : DColor.Border.subtle, lineWidth: 2)
                        .frame(width: 24, height: 24)
                    if instance.completedAt != nil {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.green)
                    }
                }
                InitialsAvatarView(name: who, size: 32, tint: tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(instance.choreTitle)
                        .font(DType.subheadline).fontWeight(.semibold)
                        .foregroundStyle(instance.completedAt != nil ? DColor.Text.secondary : DColor.Text.primary)
                        .strikethrough(instance.completedAt != nil)
                        .lineLimit(1)
                    Text(who).font(DType.caption).foregroundStyle(tint)
                }
                Spacer()
                if instance.completedAt == nil {
                    Text(instance.timeOfDay.displayName)
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .overlay(Capsule().stroke(DColor.Border.subtle, lineWidth: 1))
                }
            }
            .padding(.horizontal, DSpacing.m)
            .padding(.vertical, DSpacing.s)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Calendar Section

    private var calendarSectionCard: some View {
        VStack(spacing: 0) {
            sectionHeader(icon: "calendar", title: "Calendar",
                          color: .red, count: dayEvents.count, pendingCount: nil)
            if dayEvents.isEmpty {
                sectionEmpty("No events today", action: nil)
            } else {
                ForEach(dayEvents) { event in
                    eventRow(event)
                    if event.id != dayEvents.last?.id {
                        Divider().padding(.leading, 48)
                    }
                }
            }
        }
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(DColor.Border.subtle, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .dShadow(DShadow.medium)
    }

    private func eventRow(_ event: CalendarEvent) -> some View {
        HStack(spacing: DSpacing.m) {
            RoundedRectangle(cornerRadius: 3)
                .fill(event.addedByUserID == (iAmPartnerA ? appState.partnership?.partnerAId ?? "" : appState.partnership?.partnerBId ?? "")
                      ? DColor.Brand.primary : Color.pink)
                .frame(width: 4, height: 40)
            let hasTitle = !event.title.trimmingCharacters(in: .whitespaces).isEmpty
            Text(hasTitle ? (event.repeatsYearly ? "★ \(event.title)" : event.title) : "Untitled event")
                .font(DType.subheadline).fontWeight(.semibold)
                .foregroundStyle(hasTitle ? DColor.Text.primary : DColor.Text.secondary)
                .italic(!hasTitle)
                .lineLimit(1)
            Spacer()
            Group {
                if !event.isAllDay && !event.repeatsYearly {
                    Text(event.startDate, format: .dateTime.hour().minute())
                } else {
                    Text("All day")
                }
            }
            .font(DType.caption.weight(.medium))
            .foregroundStyle(DColor.Text.secondary)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .overlay(Capsule().stroke(DColor.Border.subtle, lineWidth: 1))
        }
        .padding(.horizontal, DSpacing.m)
        .padding(.vertical, DSpacing.s)
    }

    // MARK: - Shopping Section

    private var shoppingSectionCard: some View {
        VStack(spacing: 0) {
            sectionHeader(icon: "checklist", title: "Lists",
                          color: .orange,
                          count: activeList != nil ? uncheckedItems.filter { $0.listID == activeList?.id }.count : 0,
                          pendingCount: nil)
            if activeList == nil {
                sectionEmpty("No active shopping list", action: nil)
            } else if pendingShoppingItems.isEmpty {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("All items purchased! 🛒")
                        .font(DType.subheadline)
                        .foregroundStyle(DColor.Text.secondary)
                    Spacer()
                }
                .padding(DSpacing.m)
            } else {
                ForEach(pendingShoppingItems) { item in
                    HStack(spacing: DSpacing.m) {
                        Image(systemName: "circle")
                            .foregroundStyle(DColor.Border.subtle)
                            .frame(width: 24)
                        Text(item.name)
                            .font(DType.subheadline).fontWeight(.medium)
                            .foregroundStyle(DColor.Text.primary)
                            .lineLimit(1)
                        Spacer()
                        if !item.quantity.isEmpty {
                            Text(item.quantity)
                                .font(DType.caption.weight(.semibold))
                                .foregroundStyle(item.category.tint)
                                .padding(.horizontal, 9).padding(.vertical, 4)
                                .background(item.category.tint.opacity(0.15), in: Capsule())
                        }
                    }
                    .padding(.horizontal, DSpacing.m)
                    .padding(.vertical, DSpacing.s)
                    if item.id != pendingShoppingItems.last?.id {
                        Divider().padding(.leading, 48)
                    }
                }
                if let list = activeList {
                    let totalUnchecked = uncheckedItems.filter { $0.listID == list.id }.count
                    if totalUnchecked > 3 {
                        Text("+ \(totalUnchecked - 3) more items")
                            .font(DType.caption)
                            .foregroundStyle(DColor.Text.secondary)
                            .padding(.horizontal, DSpacing.m)
                            .padding(.bottom, DSpacing.s)
                    }
                }
            }
        }
        .background(DColor.Surface.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(DColor.Border.subtle, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .dShadow(DShadow.medium)
    }

    // MARK: - Shared helpers

    private func sectionHeader(icon: String, title: String, color: Color,
                                count: Int, pendingCount: Int?) -> some View {
        HStack(spacing: DSpacing.s) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 32, height: 32)
                .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(title.uppercased())
                .font(DType.caption.weight(.bold))
                .foregroundStyle(DColor.Text.secondary)
                .kerning(0.5)
            Spacer()
            if let pending = pendingCount, pending > 0 {
                Text("\(pending) pending")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
            } else if count == 0 {
                Text("None")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
            } else {
                Text("\(count)")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
            }
        }
        .padding(.horizontal, DSpacing.m)
        .padding(.vertical, DSpacing.s)
        .background(DColor.Surface.card)
        .overlay(Divider(), alignment: .bottom)
    }

    private func sectionEmpty(_ message: String, action: (() -> Void)?) -> some View {
        HStack {
            Text(message)
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
            Spacer()
            if let action {
                Button("Add", action: action)
                    .font(DType.caption.weight(.semibold))
                    .foregroundStyle(DColor.Brand.primary)
            }
        }
        .padding(DSpacing.m)
    }
}
