// Duet/DuetTests/Calendar/CalendarGridHelperTests.swift
import Foundation
import SwiftUI
import Testing
@testable import Duet

@Suite("CalendarGridHelper")
struct CalendarGridHelperTests {

    private func makeEvent(title: String, startDate: Date, isAllDay: Bool = false,
                           repeatsYearly: Bool = false, addedByUserID: String = "user-a") -> CalendarEvent {
        let e = CalendarEvent()
        e.title = title
        e.startDate = startDate
        e.endDate = startDate.addingTimeInterval(3600)
        e.isAllDay = isAllDay
        e.repeatsYearly = repeatsYearly
        e.addedByUserID = addedByUserID
        return e
    }

    private var today: Date { Calendar.current.startOfDay(for: Date()) }

    @Test func annualPillAppearsFirst() {
        let timed = makeEvent(title: "Meeting", startDate: today.addingTimeInterval(3600))
        let annual = makeEvent(title: "Birthday", startDate: today, repeatsYearly: true)
        let (pills, overflow) = CalendarGridHelper.pillsForDay(today, events: [timed, annual], myUserID: "user-a")
        #expect(pills.first?.isAnnual == true)
        #expect(overflow == 0)
    }

    @Test func allDayBeforeTimedEvents() {
        let timed = makeEvent(title: "Dinner", startDate: today.addingTimeInterval(7200))
        let allDay = makeEvent(title: "Holiday", startDate: today, isAllDay: true)
        let (pills, _) = CalendarGridHelper.pillsForDay(today, events: [timed, allDay], myUserID: "user-a")
        #expect(pills.first?.title == "Holiday")
    }

    @Test func overflowWhenMoreThanTwoPills() {
        let e1 = makeEvent(title: "A", startDate: today.addingTimeInterval(3600))
        let e2 = makeEvent(title: "B", startDate: today.addingTimeInterval(7200))
        let e3 = makeEvent(title: "C", startDate: today.addingTimeInterval(10800))
        let (pills, overflow) = CalendarGridHelper.pillsForDay(today, events: [e1, e2, e3], myUserID: "user-a")
        #expect(pills.count == 1)
        #expect(overflow == 2)
    }

    @Test func noOverflowForExactlyTwoPills() {
        let e1 = makeEvent(title: "A", startDate: today.addingTimeInterval(3600))
        let e2 = makeEvent(title: "B", startDate: today.addingTimeInterval(7200))
        let (pills, overflow) = CalendarGridHelper.pillsForDay(today, events: [e1, e2], myUserID: "user-a")
        #expect(pills.count == 2)
        #expect(overflow == 0)
    }

    @Test func myEventIsBlue() {
        let event = makeEvent(title: "Mine", startDate: today, addedByUserID: "user-a")
        let (pills, _) = CalendarGridHelper.pillsForDay(today, events: [event], myUserID: "user-a")
        #expect(pills.first?.color == Color.blue)
    }

    @Test func partnerEventIsPink() {
        let event = makeEvent(title: "Theirs", startDate: today, addedByUserID: "partner-b")
        let (pills, _) = CalendarGridHelper.pillsForDay(today, events: [event], myUserID: "user-a")
        #expect(pills.first?.color == Color.pink)
    }

    @Test func annualEventIsPurple() {
        let event = makeEvent(title: "Anniversary", startDate: today, repeatsYearly: true)
        let (pills, _) = CalendarGridHelper.pillsForDay(today, events: [event], myUserID: "user-a")
        #expect(pills.first?.color == Color.purple)
    }

    @Test func annualPillTitleHasStarPrefix() {
        let event = makeEvent(title: "Mom Birthday", startDate: today, repeatsYearly: true)
        let (pills, _) = CalendarGridHelper.pillsForDay(today, events: [event], myUserID: "user-a")
        #expect(pills.first?.title.hasPrefix("★") == true)
    }

    @Test func emptyForDayWithNoEvents() {
        let tomorrow = today.addingTimeInterval(86400)
        let event = makeEvent(title: "Not today", startDate: tomorrow)
        let (pills, overflow) = CalendarGridHelper.pillsForDay(today, events: [event], myUserID: "user-a")
        #expect(pills.isEmpty)
        #expect(overflow == 0)
    }

    @Test func ghostEventsNeverRenderAsPills() {
        let ghost = CalendarEvent()          // blank title, no creator
        ghost.startDate = today
        let real = makeEvent(title: "Swimming", startDate: today, addedByUserID: "user-a")
        let (pills, overflow) = CalendarGridHelper.pillsForDay(today, events: [ghost, real], myUserID: "user-a")
        #expect(pills.count == 1)
        #expect(pills.first?.title == "Swimming")
        #expect(overflow == 0)
    }

    @Test func duplicateIDEventsRenderAsOnePill() {
        // Mirror resets can leave two rows sharing one id — display-dedupe, never delete
        // (issues.md 2026-07-05). Also keeps SwiftUI ForEach ids unique.
        let sharedID = UUID()
        let a = makeEvent(title: "Rachna Session", startDate: today, addedByUserID: "user-a")
        a.id = sharedID
        let b = makeEvent(title: "Rachna Session", startDate: today, addedByUserID: "user-a")
        b.id = sharedID
        let (pills, overflow) = CalendarGridHelper.pillsForDay(today, events: [a, b], myUserID: "user-a")
        #expect(pills.count == 1)
        #expect(overflow == 0)
    }
}
