import Testing
import Foundation
@testable import Duet

@Suite("CalendarHomeTileHelper")
struct CalendarHomeTileTests {

    private func makeEvent(title: String, startDate: Date, isAllDay: Bool = false,
                           repeatsYearly: Bool = false) -> CalendarEvent {
        let e = CalendarEvent()
        e.title = title
        e.startDate = startDate
        e.endDate = startDate.addingTimeInterval(3600)
        e.isAllDay = isAllDay
        e.repeatsYearly = repeatsYearly
        return e
    }

    private var now: Date { Date() }
    private var cal: Calendar { .current }

    @Test func annualTodayTakesPriority() {
        let annualStart = cal.date(from: DateComponents(
            year: 2020, month: cal.component(.month, from: now),
            day: cal.component(.day, from: now)
        ))!
        let annual = makeEvent(title: "Anniversary", startDate: annualStart, repeatsYearly: true)
        let regular = makeEvent(title: "Meeting", startDate: now.addingTimeInterval(3600))
        let content = CalendarHomeTileHelper.content(events: [regular, annual], now: now)
        if case .annualToday(let title) = content {
            #expect(title == "Anniversary")
        } else {
            Issue.record("Expected .annualToday, got \(content)")
        }
    }

    @Test func eventTodayIsSecondPriority() {
        // Pin to 10 AM today so +2h stays within the same calendar day
        var comps = cal.dateComponents([.year, .month, .day], from: now)
        comps.hour = 10; comps.minute = 0; comps.second = 0
        let fixedNow = cal.date(from: comps)!
        let event = makeEvent(title: "Lunch", startDate: fixedNow.addingTimeInterval(7200))
        let content = CalendarHomeTileHelper.content(events: [event], now: fixedNow)
        if case .eventToday(let e) = content {
            #expect(e.title == "Lunch")
        } else {
            Issue.record("Expected .eventToday, got \(content)")
        }
    }

    @Test func upcomingWithin14DaysIsThirdPriority() {
        let nextWeek = now.addingTimeInterval(7 * 86400)
        let event = makeEvent(title: "Doctor", startDate: nextWeek)
        let content = CalendarHomeTileHelper.content(events: [event], now: now)
        if case .upcomingEvent(let e) = content {
            #expect(e.title == "Doctor")
        } else {
            Issue.record("Expected .upcomingEvent, got \(content)")
        }
    }

    @Test func emptyWhenNoEvents() {
        let content = CalendarHomeTileHelper.content(events: [], now: now)
        if case .empty = content { } else {
            Issue.record("Expected .empty, got \(content)")
        }
    }

    @Test func eventBeyond14DaysReturnsEmpty() {
        let farFuture = now.addingTimeInterval(15 * 86400)
        let event = makeEvent(title: "Far away", startDate: farFuture)
        let content = CalendarHomeTileHelper.content(events: [event], now: now)
        if case .empty = content { } else {
            Issue.record("Expected .empty, got \(content)")
        }
    }

    @Test func pastEventIgnored() {
        let yesterday = now.addingTimeInterval(-86400)
        let event = makeEvent(title: "Past", startDate: yesterday)
        let content = CalendarHomeTileHelper.content(events: [event], now: now)
        if case .empty = content { } else {
            Issue.record("Expected .empty, got \(content)")
        }
    }
}
