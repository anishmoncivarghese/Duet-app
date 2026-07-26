// Duet/Duet/Features/Chores/Services/ChoreNudgeService.swift
import Foundation
import SwiftData
import UserNotifications

@MainActor
final class ChoreNudgeService {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func sendNudge(for instance: ChoreInstance, iAmPartnerA: Bool) throws {
        // Throttle: one nudge per chore per UTC calendar day
        if let last = instance.lastNudgedAt {
            var utcCal = Calendar(identifier: .gregorian)
            utcCal.timeZone = TimeZone(identifier: "UTC")!
            if utcCal.isDateInToday(last) { return }
        }

        let event = NudgeEvent()
        event.choreInstanceId = instance.id
        event.choreTitle = instance.choreTitle
        event.sentByPartnerA = iAmPartnerA
        context.insert(event)

        instance.lastNudgedAt = Date()
        try context.save()
    }

    // Called on zone-change push — fires local notification for unconsumed nudge reminders from partner.
    // Wired into the CloudKit zone-change handler in Task 8 (DuetApp wire-up).
    func consumePendingNudges(iAmPartnerA: Bool) throws {
        let fromPartner = !iAmPartnerA
        let unconsumed = try context.fetch(FetchDescriptor<NudgeEvent>(
            predicate: #Predicate { !$0.consumed && $0.sentByPartnerA == fromPartner && !$0.isCompletion }
        ))
        for event in unconsumed {
            fireLocalNotification(choreTitle: event.choreTitle, isCompletion: false)
            event.consumed = true
        }
        if !unconsumed.isEmpty { try context.save() }
    }

    // Fires completion notifications: partner finished a task
    func consumeCompletionEvents(iAmPartnerA: Bool, partnerName: String) throws {
        let fromPartner = !iAmPartnerA
        let unconsumed = try context.fetch(FetchDescriptor<NudgeEvent>(
            predicate: #Predicate { !$0.consumed && $0.sentByPartnerA == fromPartner && $0.isCompletion }
        ))
        for event in unconsumed {
            fireLocalNotification(choreTitle: event.choreTitle, isCompletion: true, partnerName: partnerName)
            event.consumed = true
        }
        if !unconsumed.isEmpty { try context.save() }
    }

    private func fireLocalNotification(choreTitle: String, isCompletion: Bool, partnerName: String = "") {
        let content = UNMutableNotificationContent()
        if isCompletion {
            content.title = "Chore done!"
            content.body = "✅ \(partnerName) completed \(choreTitle)"
            content.sound = nil
        } else {
            content.title = "Chore reminder"
            content.body = "Hey, \(choreTitle) is still pending 👀"
            content.sound = .default
        }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: trigger
        )
        UNUserNotificationCenter.current().add(request)
    }
}
