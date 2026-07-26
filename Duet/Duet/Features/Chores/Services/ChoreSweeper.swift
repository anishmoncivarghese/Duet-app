// Duet/Duet/Features/Chores/Services/ChoreSweeper.swift
import BackgroundTasks
import Foundation
import SwiftData

@MainActor
enum ChoreSweeper {
    static let schedulerTaskID = "com.anishvarghese.Duet.chore.scheduler"
    static let cleanupTaskID   = "com.anishvarghese.Duet.chore.cleanup"

    // MARK: - Registration

    static func registerScheduler(container: ModelContainer) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: schedulerTaskID, using: nil) { task in
            scheduleNextScheduler()
            Task { @MainActor in
                let scheduler = ChoreScheduler(context: container.mainContext)
                try? scheduler.run()
                task.setTaskCompleted(success: true)
            }
        }
    }

    static func registerCleanup(container: ModelContainer) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: cleanupTaskID, using: nil) { task in
            scheduleNextCleanup()
            Task { @MainActor in
                try? runPhotoCleanup(context: container.mainContext)
                try? runNudgeCleanup(context: container.mainContext)
                task.setTaskCompleted(success: true)
            }
        }
    }

    static func scheduleNextScheduler() {
        let req = BGAppRefreshTaskRequest(identifier: schedulerTaskID)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 86400)
        try? BGTaskScheduler.shared.submit(req)
    }

    static func scheduleNextCleanup() {
        let req = BGProcessingTaskRequest(identifier: cleanupTaskID)
        req.requiresNetworkConnectivity = false
        req.requiresExternalPower = false
        req.earliestBeginDate = Date(timeIntervalSinceNow: 7 * 86400)
        try? BGTaskScheduler.shared.submit(req)
    }

    // MARK: - Work (also callable from foreground)

    static func runPhotoCleanup(context: ModelContext) throws {
        let cutoff = Date(timeIntervalSinceNow: -7 * 86400)
        // Fetch all instances with photo data, then filter completedAt in memory
        // (#Predicate doesn't support force-unwrap on optional properties)
        let candidates = try context.fetch(FetchDescriptor<ChoreInstance>(
            predicate: #Predicate { $0.proofPhotoData != nil }
        ))
        let stale = candidates.filter {
            guard let completedAt = $0.completedAt else { return false }
            return completedAt < cutoff
        }
        for instance in stale { instance.proofPhotoData = nil }
        if !stale.isEmpty { try context.save() }
    }

    static func runNudgeCleanup(context: ModelContext) throws {
        let cutoff = Date(timeIntervalSinceNow: -86400)
        let old = try context.fetch(FetchDescriptor<NudgeEvent>(
            predicate: #Predicate { $0.sentAt < cutoff }
        ))
        old.forEach { context.delete($0) }
        if !old.isEmpty { try context.save() }
    }
}
