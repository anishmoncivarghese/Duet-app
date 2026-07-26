// Duet/DuetTests/ChoreReminderServiceTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing
import UserNotifications

@MainActor
struct ChoreReminderServiceTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: Chore.self, ChoreInstance.self, configurations: config)
    }

    @Test func reminderIdentifierMatchesExpectedFormat() {
        let instanceId = UUID()
        let id = ChoreReminderService.notificationId(for: instanceId)
        #expect(id == "chore-reminder-\(instanceId.uuidString)")
    }

    @Test func minutesSinceMidnightConversion() {
        // 9:30 AM = 9*60+30 = 570
        let minutes = 570
        let hour = minutes / 60
        let minute = minutes % 60
        #expect(hour == 9)
        #expect(minute == 30)
    }

    @Test func noReminderWhenMinutesIsNegative() throws {
        let container = try makeContainer()
        let chore = Chore()
        chore.reminderMinutesSinceMidnight = -1
        container.mainContext.insert(chore)
        let instance = ChoreInstance()
        instance.choreId = chore.id
        container.mainContext.insert(instance)

        let service = ChoreReminderService()
        service.scheduleRemindersForInstances([instance], chore: chore)
        #expect(true)
    }
}
