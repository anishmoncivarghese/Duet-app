// Duet/Duet/Features/Chores/Services/ChoreReminderService.swift
import Foundation
import UserNotifications

final class ChoreReminderService {

    static func notificationId(for instanceId: UUID) -> String {
        "chore-reminder-\(instanceId.uuidString)"
    }

    func scheduleRemindersForInstances(_ instances: [ChoreInstance], chore: Chore) {
        guard chore.reminderMinutesSinceMidnight >= 0 else { return }
        let hour = chore.reminderMinutesSinceMidnight / 60
        let minute = chore.reminderMinutesSinceMidnight % 60
        let center = UNUserNotificationCenter.current()

        for instance in instances where instance.completedAt == nil {
            let content = UNMutableNotificationContent()
            content.title = "Chore reminder"
            content.body = "\(chore.title) is due"
            content.sound = .default

            var comps = Calendar.current.dateComponents([.year, .month, .day], from: instance.dueDate)
            comps.hour = hour
            comps.minute = minute

            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(
                identifier: Self.notificationId(for: instance.id),
                content: content,
                trigger: trigger
            )
            center.add(request)
        }
    }

    func cancelReminders(for instances: [ChoreInstance]) {
        let ids = instances.map { Self.notificationId(for: $0.id) }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    func cancelAllRemindersForChore(choreId: UUID, instances: [ChoreInstance]) {
        let ids = instances.filter { $0.choreId == choreId }.map { Self.notificationId(for: $0.id) }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }
}
