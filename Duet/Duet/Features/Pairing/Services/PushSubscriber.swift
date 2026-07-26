import UIKit

@MainActor
enum PushSubscriber {
    /// Registers the app for remote notifications. Idempotent.
    static func registerIfNeeded() {
        UIApplication.shared.registerForRemoteNotifications()
    }
}
