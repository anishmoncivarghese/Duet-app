import SwiftUI

// MARK: - Segment

enum DaySegment { case timeline, journal }

struct CalendarDayView: View {
    let selectedDate: Date
    let events: [CalendarEvent]        // ALL events (filtered internally)
    let myUserID: String
    let onSelectEvent: (CalendarEvent) -> Void
    let onAddEvent: (Date) -> Void
    var journalCoordinator: JournalCoordinator? = nil
    var journalDates: Set<Date> = []

    @State private var currentDate: Date
    @State private var selectedSegment: DaySegment = .timeline
    private let calendar = Calendar.current
    private let hourHeight: CGFloat = 60

    init(selectedDate: Date, events: [CalendarEvent], myUserID: String,
         onSelectEvent: @escaping (CalendarEvent) -> Void, onAddEvent: @escaping (Date) -> Void,
         journalCoordinator: JournalCoordinator? = nil, journalDates: Set<Date> = []) {
        self.selectedDate = selectedDate
        self.events = events
        self.myUserID = myUserID
        self.onSelectEvent = onSelectEvent
        self.onAddEvent = onAddEvent
        self.journalCoordinator = journalCoordinator
        self.journalDates = journalDates
        _currentDate = State(initialValue: selectedDate)
        // Always open on Timeline — the day view is primarily the schedule; Journal
        // is a deliberate second tab the user taps into.
        _selectedSegment = State(initialValue: .timeline)
    }

    private var weekDates: [Date] {
        let weekday = calendar.component(.weekday, from: currentDate) - 1
        guard let sunday = calendar.date(byAdding: .day, value: -weekday, to: currentDate) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: sunday) }
    }

    private var dayEvents: [CalendarEvent] {
        // Same-id duplicate rows (mirror-reset artifacts) render once — display-deduped,
        // never deleted (issues.md 2026-07-05).
        var seen = Set<UUID>()
        return events.filter { event in
            // Hide ONLY genuine "ghost" events — a default CalendarEvent() with both an empty
            // title AND no creator. A real event always has a creator, so this can never hide
            // a real event whose title is briefly blank mid-sync (it would just show untitled).
            let titleEmpty = event.title.trimmingCharacters(in: .whitespaces).isEmpty
            let noCreator = event.addedByUserID.trimmingCharacters(in: .whitespaces).isEmpty
            if titleEmpty && noCreator { return false }
            let matchesDay: Bool
            if event.repeatsYearly {
                let eventComps = calendar.dateComponents([.month, .day], from: event.startDate)
                let dateComps = calendar.dateComponents([.month, .day], from: currentDate)
                matchesDay = eventComps.month == dateComps.month && eventComps.day == dateComps.day
            } else {
                matchesDay = calendar.isDate(event.startDate, inSameDayAs: currentDate)
            }
            return matchesDay && seen.insert(event.id).inserted
        }
    }

    private var allDayEvents: [CalendarEvent] {
        dayEvents.filter { $0.isAllDay || $0.repeatsYearly }
    }

    private var timedEvents: [CalendarEvent] {
        dayEvents.filter { !$0.isAllDay && !$0.repeatsYearly }
    }

    var body: some View {
        VStack(spacing: 0) {
            weekStrip
            Divider()
            dateHeader
            Divider()
            if journalCoordinator != nil {
                segmentControl
                Divider()
            }
            if selectedSegment == .timeline || journalCoordinator == nil {
                timelineContent
            } else {
                JournalDayView(date: currentDate, coordinator: journalCoordinator!)
            }
        }
        .background(DColor.Surface.base)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { onAddEvent(currentDate) } label: {
                    Image(systemName: "plus")
                }
            }
        }
    }

    // MARK: - Segment control

    private var segmentControl: some View {
        HStack(spacing: 4) {
            segButton(.timeline, label: "Timeline", icon: "calendar")
            segButton(.journal, label: "Journal", icon: "book.closed.fill")
        }
        .padding(4)
        .background(DColor.Surface.card, in: Capsule())
        .overlay(Capsule().stroke(DColor.Border.subtle, lineWidth: 1))
        .padding(.horizontal, DSpacing.m)
        .padding(.vertical, DSpacing.s)
    }

    private func segButton(_ seg: DaySegment, label: String, icon: String) -> some View {
        let selected = selectedSegment == seg
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { selectedSegment = seg }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                Text(label).font(DType.subheadline.weight(.semibold))
            }
            .foregroundStyle(selected ? .white : DColor.Text.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(selected ? DColor.Brand.primary : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Timeline content (existing body content)

    private var timelineContent: some View {
        ScrollViewReader { proxy in
            ScrollView {
                ZStack(alignment: .topLeading) {
                    timelineRuler
                    allDayBanner
                    eventBlocks
                    if calendar.isDateInToday(currentDate) { currentTimeLine }
                }
                .frame(height: 24 * hourHeight + 60)
                .contentShape(Rectangle())
                .onTapGesture(coordinateSpace: .local) { point in
                    let y = point.y - 60  // subtract all-day banner offset
                    guard y > 0 else { return }
                    let totalMinutes = Int(y / hourHeight * 60)
                    let hour = min(23, totalMinutes / 60)
                    let minute = (totalMinutes % 60 / 15) * 15
                    if let tappedDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: currentDate) {
                        onAddEvent(tappedDate)
                    }
                }
            }
            .onAppear {
                let hour = calendar.component(.hour, from: Date())
                proxy.scrollTo("hour-\(max(0, hour - 1))", anchor: .top)
            }
        }
    }

    // MARK: - Week strip

    private var weekStrip: some View {
        HStack(spacing: 0) {
            ForEach(weekDates, id: \.self) { date in
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) { currentDate = date }
                } label: {
                    VStack(spacing: 2) {
                        Text(date.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 11))
                            .foregroundStyle(DColor.Text.secondary)
                        ZStack {
                            if calendar.isDate(date, inSameDayAs: currentDate) {
                                Circle().fill(Color.red).frame(width: 28, height: 28)
                            } else if calendar.isDateInToday(date) {
                                Circle().stroke(Color.red, lineWidth: 1.5).frame(width: 28, height: 28)
                            }
                            Text("\(calendar.component(.day, from: date))")
                                .font(.system(size: 14, weight: calendar.isDate(date, inSameDayAs: currentDate) ? .bold : .regular))
                                .foregroundStyle(calendar.isDate(date, inSameDayAs: currentDate) ? .white : DColor.Text.primary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DSpacing.s)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Date header

    private var dateHeader: some View {
        Text(currentDate.formatted(.dateTime.weekday(.wide).month(.wide).day().year()))
            .font(DType.subheadline)
            .fontWeight(.semibold)
            .foregroundStyle(DColor.Text.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DSpacing.l)
            .padding(.vertical, DSpacing.s)
    }

    // MARK: - Timeline ruler

    private var timelineRuler: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                HStack(alignment: .top, spacing: 0) {
                    Text(hourLabel(hour))
                        .font(.system(size: 11))
                        .foregroundStyle(DColor.Text.secondary)
                        .frame(width: 52, alignment: .trailing)
                        .offset(y: -6)
                    Rectangle()
                        .fill(Color(white: 0.2))
                        .frame(height: 0.5)
                        .frame(maxWidth: .infinity)
                }
                .frame(height: hourHeight, alignment: .top)
                .id("hour-\(hour)")
            }
        }
        .padding(.top, 60)
    }

    // MARK: - All-day banner

    private var allDayBanner: some View {
        Group {
            if !allDayEvents.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(allDayEvents) { event in
                        Button { onSelectEvent(event) } label: {
                            Text((event.repeatsYearly ? "★ " : "") + event.title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(pillColor(event), in: RoundedRectangle(cornerRadius: 4))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 52)
                .frame(height: 60, alignment: .bottom)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }

    // MARK: - Timed event blocks

    private var eventBlocks: some View {
        ZStack(alignment: .topLeading) {
            ForEach(timedEvents) { event in
                let top = eventPosition(event).0
                let height = eventPosition(event).1
                Button { onSelectEvent(event) } label: {
                    HStack(alignment: .top, spacing: 4) {
                        Rectangle()
                            .fill(pillColor(event))
                            .frame(width: 3)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(event.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                            Text(event.startDate.formatted(date: .omitted, time: .shortened))
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        Spacer()
                        initialsCircle(event)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(pillColor(event).opacity(0.85), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .frame(height: max(height, 30))
                .padding(.leading, 52)
                .padding(.trailing, DSpacing.m)
                .offset(y: top + 60)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    // MARK: - Current time line

    private var currentTimeLine: some View {
        let now = Date()
        let minutes = CGFloat(calendar.component(.hour, from: now)) * 60
            + CGFloat(calendar.component(.minute, from: now))
        let y = minutes / 60 * hourHeight + 60
        return HStack(spacing: 0) {
            Text(now.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(Color.red, in: Capsule())
                .frame(width: 52)
            Rectangle()
                .fill(Color.red)
                .frame(height: 1)
        }
        .offset(y: y)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Helpers

    private func eventPosition(_ event: CalendarEvent) -> (top: CGFloat, height: CGFloat) {
        let startMinutes = CGFloat(calendar.component(.hour, from: event.startDate)) * 60
            + CGFloat(calendar.component(.minute, from: event.startDate))
        let endMinutes = CGFloat(calendar.component(.hour, from: event.endDate)) * 60
            + CGFloat(calendar.component(.minute, from: event.endDate))
        let duration = max(endMinutes - startMinutes, 30)
        return (startMinutes / 60 * hourHeight, duration / 60 * hourHeight)
    }

    private func pillColor(_ event: CalendarEvent) -> Color {
        event.repeatsYearly ? .purple : (event.addedByUserID == myUserID ? .blue : .pink)
    }

    private func hourLabel(_ hour: Int) -> String {
        hour == 0 ? "12 AM" : hour < 12 ? "\(hour) AM" : hour == 12 ? "12 PM" : "\(hour - 12) PM"
    }

    private func initialsCircle(_ event: CalendarEvent) -> some View {
        let parts = event.addedByName.split(separator: " ")
        let letters = parts.prefix(2).compactMap { $0.first }.map(String.init).joined().uppercased()
        let initials = letters.isEmpty ? String(event.addedByName.prefix(1)).uppercased() : letters
        return Text(initials.isEmpty ? "?" : initials)
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 18, height: 18)
            .background(event.addedByUserID == myUserID ? Color.blue : Color.pink, in: Circle())
    }
}
