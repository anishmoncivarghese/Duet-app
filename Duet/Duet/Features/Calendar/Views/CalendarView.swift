import SwiftData
import SwiftUI

// Wrapper to allow Date to be used with sheet(item:)
private struct IdentifiableDate: Identifiable {
    let id = UUID()
    let date: Date
}

struct CalendarView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(JournalCoordinator.self) private var journalCoordinator: JournalCoordinator?
    @Environment(CalendarCoordinator.self) private var calendarCoordinator: CalendarCoordinator?
    @Query private var events: [CalendarEvent]

    @State private var displayMonth = Date()
    @State private var selectedEvent: CalendarEvent?
    @State private var addEventDate: IdentifiableDate?
    @State private var showDayView = false
    @State private var dayViewDate = Date()
    @State private var journalDates: Set<Date> = []

    private var currentUserID: String {
        UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
    }

    private var monthTitle: String {
        displayMonth.formatted(.dateTime.month(.wide).year())
    }

    var body: some View {
        CalendarMonthGrid(
            displayMonth: displayMonth,
            events: events,
            myUserID: currentUserID,
            onSelectDate: { date in
                dayViewDate = date
                showDayView = true
            },
            onTapAdd: { addEventDate = IdentifiableDate(date: displayMonth) },
            journalDates: journalDates
        )
        .padding(.horizontal, DSpacing.m)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(DColor.Surface.base)
        .navigationTitle(monthTitle)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                HStack(spacing: DSpacing.s) {
                    Button {
                        shift(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    Button {
                        shift(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    let date = Calendar.current.isDate(displayMonth, equalTo: Date(), toGranularity: .month)
                        ? Date() : displayMonth
                    addEventDate = IdentifiableDate(date: date)
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .navigationDestination(isPresented: $showDayView) {
            CalendarDayView(
                selectedDate: dayViewDate,
                events: events,
                myUserID: currentUserID,
                onSelectEvent: { selectedEvent = $0 },
                onAddEvent: { addEventDate = IdentifiableDate(date: $0) },
                journalCoordinator: journalCoordinator,
                journalDates: journalDates
            )
        }
        .sheet(item: $selectedEvent) { event in
            CalendarEventDetailSheet(event: event)
        }
        .sheet(item: $addEventDate) { wrapper in
            AddEditEventSheet(existingEvent: nil, prefilledDate: wrapper.date)
        }
        .task(id: events.map(\.id)) {
            await CalendarNotificationService.handleIncomingEvents(events)
        }
        .task {
            journalDates = (try? journalCoordinator?.datesWithEntries()) ?? []
            // Pull changes (tombstones first), then heal any locally-missing rows (add-only),
            // then log ghosts. Ghosts are hidden by the display filter, never deleted — deleting
            // a mirror-linked ghost can cloud-delete the real event (issues.md 2026-07-03).
            await calendarCoordinator?.handleIncomingZoneChange()
            await calendarCoordinator?.reconcileMissingEvents()
            calendarCoordinator?.logGhostEvents()
        }
    }

    private func shift(by delta: Int) {
        guard let shifted = Calendar.current.date(byAdding: .month, value: delta, to: displayMonth) else { return }
        displayMonth = shifted
    }
}
