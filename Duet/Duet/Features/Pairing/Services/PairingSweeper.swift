import BackgroundTasks
import Foundation
import SwiftData

@MainActor
enum PairingSweeper {
    static let taskID = "com.anishvarghese.Duet.pairing.sweep"

    static func register(container: ModelContainer, gateway: CloudKitGateway) {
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
        request.earliestBeginDate = Date().addingTimeInterval(TimeInterval(PairingConstants.sweepIntervalDays * 24 * 3600))
        try? BGTaskScheduler.shared.submit(request)
    }

    static func runSweep(context: ModelContext, gateway: CloudKitGateway) async {
        // Expire local unpaired records older than 30 days → .solo
        let fetched = (try? context.fetch(FetchDescriptor<Partnership>())) ?? []
        for p in fetched where p.pairingStatus == .unpaired {
            if let u = p.unpairedAt,
               Date().timeIntervalSince(u) > TimeInterval(PairingConstants.rePairWindowDays * 24 * 3600) {
                p.pairingStatus = .solo
                p.unpairedAt = nil
                try? context.save()
            }
        }
        // Server-side manual-code cleanup handled on submit/cancel in v1.
    }
}
