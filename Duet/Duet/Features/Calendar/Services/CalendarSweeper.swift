// Duet/Duet/Features/Calendar/Services/CalendarSweeper.swift
import BackgroundTasks
import Foundation
import OSLog
import SwiftData

enum CalendarSweeper {

    static let taskIdentifier = "com.anishvarghese.Duet.calendarSweep"
    private static let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "calendar")

    static func register(container: ModelContainer) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let refreshTask = task as? BGAppRefreshTask else { return }
            refreshTask.expirationHandler = { refreshTask.setTaskCompleted(success: false) }
            Task { @MainActor in
                let ctx = ModelContext(container)
                await CalendarNotificationService.sweepOnLaunch(context: ctx)
                refreshTask.setTaskCompleted(success: true)
                scheduleNext()
            }
        }
    }

    static func scheduleNext() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 12 * 3600)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            logger.error("Failed to schedule calendar sweep: \(error)")
        }
    }
}
