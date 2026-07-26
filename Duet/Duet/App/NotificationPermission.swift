// Duet/Duet/App/NotificationPermission.swift
// Contextual notification-permission request. Asked at moments where the value is
// obvious (pairing completed → message banners; setting a reminder → alerts), NOT
// at cold launch — a launch-time prompt with zero context gets reflex-denied and
// silently kills message notifications forever.
import UserNotifications

enum NotificationPermission {
    /// Requests authorization only while the status is still undetermined; no-ops
    /// (and never re-prompts) once the user has decided either way.
    static func requestIfNeeded() {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            center.requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in }
        }
    }
}
