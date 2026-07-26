import CloudKit
import UIKit
import UserNotifications

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static var shared: AppDelegate?
    var onShareAccepted: ((CKShare.Metadata) -> Void)?
    var onRemoteNotification: (() -> Void)?

    func application(_ app: UIApplication, didFinishLaunchingWithOptions opts: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        AppDelegate.shared = self
        UNUserNotificationCenter.current().delegate = self
        // Authorization is NOT requested here — NotificationPermission.requestIfNeeded()
        // asks contextually (on pairing success / when a reminder is set) instead of
        // ambushing the user at first launch.
        // iOS re-launched the app in background due to a significant location change.
        // Configure and upload immediately using cached partnership info (no SwiftData needed).
        if opts?[.location] != nil {
            Task { @MainActor in LocationUploadService.shared.handleBackgroundLaunch() }
        }
        return true
    }

    func application(_ application: UIApplication, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        onShareAccepted?(metadata)
    }

    func application(_ app: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        // A "Request location" push wakes us to upload one fresh fix — route it there
        // (and NOT through the general coordinator fan-out) so it's fast + focused.
        if let notif = CKNotification(fromRemoteNotificationDictionary: userInfo),
           notif.subscriptionID?.hasPrefix("locreq.") == true {
            await LocationUploadService.shared.fulfillLocationRequest()
            return .newData
        }
        onRemoteNotification?()
        return .newData
    }

    // MARK: - UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let category = response.notification.request.content.categoryIdentifier
        let fields = CKQueryFields(userInfo: userInfo)
        // CloudKit pushes nest fields under ck.qry.rec.fields; our locally-posted
        // message notifications put threadID at the top level. Accept either.
        let threadIDStr = fields.string("threadID") ?? (userInfo["threadID"] as? String)
        if let threadIDStr,
           let threadID = UUID(uuidString: threadIDStr) {
            Task { @MainActor in
                NotificationCenter.default.post(name: .duetOpenThread, object: threadID)
            }
        }
        if category == "rules.version",
           let ruleIDStr = fields.string("ruleID"),
           let ruleID = UUID(uuidString: ruleIDStr) {
            Task { @MainActor in
                NotificationCenter.default.post(name: .duetOpenRule, object: ruleID)
            }
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
    }
}

extension Notification.Name {
    static let duetOpenThread = Notification.Name("duet.openThread")
    static let duetOpenRule = Notification.Name("duet.openRule")
}
