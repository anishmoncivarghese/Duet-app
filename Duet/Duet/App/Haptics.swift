import UIKit

/// Thin wrapper over UIKit feedback generators. `prepare()` is internalized
/// so callers don't worry about first-tap latency.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let notify = UINotificationFeedbackGenerator()

    static func impactLight() {
        light.prepare()
        light.impactOccurred()
    }

    static func impactMedium() {
        medium.prepare()
        medium.impactOccurred()
    }

    static func success() {
        notify.prepare()
        notify.notificationOccurred(.success)
    }

    static func warning() {
        notify.prepare()
        notify.notificationOccurred(.warning)
    }

    static func error() {
        notify.prepare()
        notify.notificationOccurred(.error)
    }
}
