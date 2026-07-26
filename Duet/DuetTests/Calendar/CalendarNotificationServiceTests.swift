// Duet/DuetTests/Calendar/CalendarNotificationServiceTests.swift
import Testing
import Foundation
import UserNotifications
@testable import Duet

@Suite("CalendarNotificationService")
struct CalendarNotificationServiceTests {

    // MARK: Notification IDs

    @Test func reminderIDFormat() {
        let id = UUID()
        #expect(CalendarNotificationService.reminderID(for: id) == "cal-reminder-\(id.uuidString)")
    }

    @Test func annualIDFormat() {
        let id = UUID()
        #expect(CalendarNotificationService.annualID(for: id) == "cal-annual-\(id.uuidString)")
    }

    @Test func partnerAddedIDFormat() {
        let id = UUID()
        #expect(CalendarNotificationService.partnerAddedID(for: id) == "cal-added-\(id.uuidString)")
    }

    // MARK: Annual trigger DateComponents

    @Test func annualTriggerComponentsFromStartDate() {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 6
        comps.day = 15
        comps.hour = 10
        comps.minute = 30
        let startDate = Calendar.current.date(from: comps)!
        let triggerComps = CalendarNotificationService.annualTriggerComponents(for: startDate)
        #expect(triggerComps.month == 6)
        #expect(triggerComps.day == 15)
        #expect(triggerComps.hour == 8)
        #expect(triggerComps.minute == 0)
        #expect(triggerComps.year == nil)  // no year — fires every year
    }

    // MARK: Self-notification guard

    @Test func partnerAddedGuardBlocksOwnEvents() {
        let myID = "my-record-id"
        let event = CalendarEvent()
        event.addedByUserID = myID
        #expect(CalendarNotificationService.shouldNotifyPartnerAdded(event, myUserID: myID) == false)
    }

    @Test func partnerAddedGuardAllowsPartnerEvents() {
        let event = CalendarEvent()
        event.addedByUserID = "partner-record-id"
        #expect(CalendarNotificationService.shouldNotifyPartnerAdded(event, myUserID: "my-record-id") == true)
    }

    @Test func partnerAddedGuardBlocksEmptyUserID() {
        let event = CalendarEvent()
        event.addedByUserID = ""
        #expect(CalendarNotificationService.shouldNotifyPartnerAdded(event, myUserID: "my-id") == false)
    }

    // MARK: Reminder body

    @Test func reminderBodyAllDay() {
        let event = CalendarEvent()
        event.title = "Birthday"
        event.isAllDay = true
        #expect(CalendarNotificationService.reminderBody(for: event) == "All day")
    }

    @Test func partnerAddedBodyAllDay() {
        let event = CalendarEvent()
        event.title = "Party"
        event.addedByName = "Teenu"
        event.isAllDay = true
        var comps = DateComponents()
        comps.year = 2026; comps.month = 6; comps.day = 20
        event.startDate = Calendar.current.date(from: comps)!
        let body = CalendarNotificationService.partnerAddedBody(for: event)
        #expect(body.contains("Party"))
        #expect(body.contains("all day"))
    }
}
