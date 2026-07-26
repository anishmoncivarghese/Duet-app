import Foundation
import Testing
@testable import Duet

struct UpcomingEventHelperTests {

    private func event(title: String = "E", start: Date, end: Date? = nil, allDay: Bool = false) -> CalendarEvent {
        let e = CalendarEvent()
        e.title = title
        e.startDate = start
        e.endDate = end ?? start
        e.isAllDay = allDay
        e.addedByUserID = "userA"
        return e
    }

    @Test func pastTimedEventTodayIsExcluded() {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let past = event(title: "Test", start: now.addingTimeInterval(-2 * 3600))
        #expect(UpcomingEventHelper.nextUpcomingEvent(in: [past], now: now) == nil)
    }

    @Test func futureAndOngoingEventsAreIncludedEarliestFirst() {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let ongoing = event(title: "Ongoing", start: now.addingTimeInterval(-600),
                            end: now.addingTimeInterval(600))
        let future = event(title: "Later", start: now.addingTimeInterval(7200))
        let picked = UpcomingEventHelper.nextUpcomingEvent(in: [future, ongoing], now: now)
        #expect(picked?.title == "Ongoing")
    }

    @Test func allDayEventStaysVisibleItsWholeDay() {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: Date(timeIntervalSince1970: 1_750_000_000))
        let lateEvening = dayStart.addingTimeInterval(22 * 3600)
        let allDay = event(title: "Anniversary trip", start: dayStart, allDay: true)
        #expect(UpcomingEventHelper.nextUpcomingEvent(in: [allDay], now: lateEvening)?.title == "Anniversary trip")
        let nextDay = dayStart.addingTimeInterval(25 * 3600)
        #expect(UpcomingEventHelper.nextUpcomingEvent(in: [allDay], now: nextDay) == nil)
    }

    @Test func ghostEventsAreSkipped() {
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let ghost = event(title: "  ", start: now.addingTimeInterval(3600))
        #expect(UpcomingEventHelper.nextUpcomingEvent(in: [ghost], now: now) == nil)
    }

    @Test func annualEventsNeverAppearOnTheCard() {
        // Documents current behavior: repeatsYearly events keep their original-year
        // startDate, so they never surface on the Upcoming card (pre-existing; the old
        // startOfDay filter excluded them too). Follow-up candidate, not a regression.
        let now = Date(timeIntervalSince1970: 1_750_000_000)
        let annual = event(title: "Anniversary", start: now.addingTimeInterval(-400 * 86_400))
        annual.repeatsYearly = true
        #expect(UpcomingEventHelper.nextUpcomingEvent(in: [annual], now: now) == nil)
    }
}
