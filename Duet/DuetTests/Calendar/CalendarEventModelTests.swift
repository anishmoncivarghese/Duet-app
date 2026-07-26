import Testing
import SwiftData
import Foundation
@testable import Duet

@MainActor
@Suite("CalendarEvent model")
struct CalendarEventModelTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: CalendarEvent.self, configurations: config)
    }

    @Test func defaultsAreCloudKitSafe() throws {
        let container = try makeContainer()
        let event = CalendarEvent()
        container.mainContext.insert(event)
        try container.mainContext.save()
        let fetched = try container.mainContext.fetch(FetchDescriptor<CalendarEvent>())
        #expect(fetched.count == 1)
        #expect(fetched[0].title == "")
        #expect(fetched[0].isAllDay == false)
        #expect(fetched[0].repeatsYearly == false)
        #expect(fetched[0].reminderMinutesBefore == -1)
        #expect(fetched[0].addedByUserID == "")
    }

    @Test func insertAndFetchRoundtrip() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let event = CalendarEvent()
        event.title = "Date Night"
        event.addedByUserID = "user-abc"
        event.addedByName = "Anish"
        event.repeatsYearly = false
        event.reminderMinutesBefore = 30
        ctx.insert(event)
        try ctx.save()
        let fetched = try ctx.fetch(FetchDescriptor<CalendarEvent>())
        #expect(fetched[0].title == "Date Night")
        #expect(fetched[0].reminderMinutesBefore == 30)
    }

    @Test func annualEventFields() throws {
        let container = try makeContainer()
        let ctx = container.mainContext
        let birthday = CalendarEvent()
        birthday.title = "Mom's Birthday"
        birthday.repeatsYearly = true
        birthday.isAllDay = true
        ctx.insert(birthday)
        try ctx.save()
        let fetched = try ctx.fetch(FetchDescriptor<CalendarEvent>())
        #expect(fetched[0].repeatsYearly == true)
        #expect(fetched[0].isAllDay == true)
    }
}
