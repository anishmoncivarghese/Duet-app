import Foundation
import SwiftData
import UserNotifications

enum CalendarNotificationService {

    // MARK: - Notification IDs (deterministic, cancellable by ID)

    static func reminderID(for eventID: UUID) -> String { "cal-reminder-\(eventID.uuidString)" }
    static func annualID(for eventID: UUID) -> String { "cal-annual-\(eventID.uuidString)" }
    static func partnerAddedID(for eventID: UUID) -> String { "cal-added-\(eventID.uuidString)" }

    // MARK: - Schedule / cancel

    static func schedule(_ event: CalendarEvent) async {
        cancel(eventID: event.id)
        let center = UNUserNotificationCenter.current()

        if event.reminderMinutesBefore >= 0 {
            let content = UNMutableNotificationContent()
            content.title = event.title
            content.body = reminderBody(for: event)
            content.sound = .default
            let fireDate = event.startDate.addingTimeInterval(-Double(event.reminderMinutesBefore) * 60)
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(identifier: reminderID(for: event.id), content: content, trigger: trigger)
            try? await center.add(request)
        }

        if event.repeatsYearly {
            let content = UNMutableNotificationContent()
            content.title = "Today: \(event.title)"
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: annualTriggerComponents(for: event.startDate),
                repeats: true
            )
            let request = UNNotificationRequest(identifier: annualID(for: event.id), content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    static func cancel(eventID: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [
            reminderID(for: eventID),
            annualID(for: eventID),
            partnerAddedID(for: eventID),
        ])
    }

    static func schedulePartnerAdded(_ event: CalendarEvent) async {
        let myID = UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
        guard shouldNotifyPartnerAdded(event, myUserID: myID) else { return }
        guard UserDefaults.standard.object(forKey: "cal.notifyPartnerAdded") as? Bool ?? true else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(event.addedByName) added an event"
        content.body = partnerAddedBody(for: event)
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: partnerAddedID(for: event.id),
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Batch handler (called on .task in CalendarView)

    static func cancelDeletedEventNotifications(currentEvents: [CalendarEvent]) {
        let knownKey = "cal.knownEventIDs"
        let currentIDs = Set(currentEvents.map { $0.id.uuidString })
        let knownIDs = Set(UserDefaults.standard.stringArray(forKey: knownKey) ?? [])
        let deletedIDs = knownIDs.subtracting(currentIDs)
        for idString in deletedIDs {
            if let uuid = UUID(uuidString: idString) {
                cancel(eventID: uuid)
            }
        }
        // Also prune the remindersScheduled and partnerAddedFired sets
        let scheduledKey = "cal.remindersScheduled"
        let firedKey = "cal.partnerAddedFired"
        let scheduledFiltered = (UserDefaults.standard.stringArray(forKey: scheduledKey) ?? []).filter { currentIDs.contains($0) }
        let firedFiltered = (UserDefaults.standard.stringArray(forKey: firedKey) ?? []).filter { currentIDs.contains($0) }
        UserDefaults.standard.set(Array(currentIDs), forKey: knownKey)
        UserDefaults.standard.set(scheduledFiltered, forKey: scheduledKey)
        UserDefaults.standard.set(firedFiltered, forKey: firedKey)
    }

    static func handleIncomingEvents(_ events: [CalendarEvent]) async {
        cancelDeletedEventNotifications(currentEvents: events)
        let myID = UserDefaults.standard.string(forKey: "duet.userRecordName") ?? ""
        let firedKey = "cal.partnerAddedFired"
        let scheduledKey = "cal.remindersScheduled"
        var fired = Set(UserDefaults.standard.stringArray(forKey: firedKey) ?? [])
        var scheduled = Set(UserDefaults.standard.stringArray(forKey: scheduledKey) ?? [])
        for event in events {
            let idString = event.id.uuidString
            // Schedule reminders for ALL events (own + partner) if not already scheduled
            if !scheduled.contains(idString) {
                await schedule(event)
                scheduled.insert(idString)
            }
            // Fire partner-added notification only for partner's events
            if !fired.contains(idString), shouldNotifyPartnerAdded(event, myUserID: myID) {
                await schedulePartnerAdded(event)
                fired.insert(idString)
            }
        }
        UserDefaults.standard.set(Array(fired), forKey: firedKey)
        UserDefaults.standard.set(Array(scheduled), forKey: scheduledKey)
    }

    // MARK: - Testable helpers (internal for tests)

    static func annualTriggerComponents(for startDate: Date) -> DateComponents {
        let cal = Calendar.current
        let source = cal.dateComponents([.month, .day], from: startDate)
        var comps = DateComponents()
        comps.month = source.month
        comps.day = source.day
        comps.hour = 8
        comps.minute = 0
        return comps
    }

    static func shouldNotifyPartnerAdded(_ event: CalendarEvent, myUserID: String) -> Bool {
        !event.addedByUserID.isEmpty && event.addedByUserID != myUserID
    }

    // MARK: - Background sweep

    static func sweepOnLaunch(context: ModelContext) async {
        // Annual notifications use repeating triggers — no re-scheduling needed.
    }

    static func reminderBody(for event: CalendarEvent) -> String {
        if event.isAllDay { return "All day" }
        return event.startDate.formatted(date: .omitted, time: .shortened)
    }

    static func partnerAddedBody(for event: CalendarEvent) -> String {
        let dateStr = event.startDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        if event.isAllDay { return "'\(event.title)' all day on \(dateStr)" }
        let timeStr = event.startDate.formatted(date: .omitted, time: .shortened)
        return "'\(event.title)' on \(dateStr) at \(timeStr)"
    }
}
