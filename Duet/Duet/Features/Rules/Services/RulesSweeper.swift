// Duet/Duet/Features/Rules/Services/RulesSweeper.swift
import BackgroundTasks
import Foundation
import OSLog
import SwiftData

@MainActor
enum RulesSweeper {
    static let taskID = "com.anishvarghese.Duet.rules.sweep"
    private static let gracePeriodSeconds: TimeInterval = 30 * 86400
    private static let logger = Logger(subsystem: "com.anishvarghese.Duet", category: "rules")

    static func register(container: ModelContainer, gateway: RulesGateway) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
            scheduleNext()
            Task { @MainActor in
                await runSweep(context: container.mainContext, gateway: gateway)
                task.setTaskCompleted(success: true)
            }
        }
    }

    static func scheduleNext() {
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = Date().addingTimeInterval(86400) // ~24h
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Hard-deletes Rule records whose 30-day grace period has expired.
    /// Safe to call from foreground on app launch (cheap predicate scan).
    static func runSweep(context: ModelContext, gateway: RulesGateway) async {
        let cutoff = Date(timeIntervalSinceNow: -gracePeriodSeconds)
        let expired = (try? context.fetch(
            FetchDescriptor<Rule>(
                predicate: #Predicate { $0.deletedAt != nil && $0.deletedAt! < cutoff }
            )
        )) ?? []
        for rule in expired {
            do {
                try await gateway.deleteRule(id: rule.id)
                context.delete(rule)   // cascade removes RuleVersions + Thread
                try? context.save()
                logger.info("RulesSweeper: hard-deleted rule \(rule.id, privacy: .public)")
            } catch {
                logger.error("RulesSweeper: failed to delete rule \(rule.id, privacy: .public): \(String(describing: error), privacy: .public)")
            }
        }
    }
}
