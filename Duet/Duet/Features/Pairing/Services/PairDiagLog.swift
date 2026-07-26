import Foundation

/// Durable diagnostic ring buffer for `🔑PAIR` pairing logs.
///
/// `OSLogStore(.currentProcessIdentifier)` only sees the *current* app session,
/// so a pairing flow that spans multiple launches (delete → reinstall → onboard
/// → "already paired" → unpair → re-pair) loses the decisive `finalizeAcceptor`
/// line if it ran in an earlier launch. This buffer persists each line to
/// `UserDefaults` so the full multi-launch flow is captured.
///
/// Diagnostics-only. `log(_:)` still calls `NSLog` so unified-logging output is
/// unchanged. RETAINED intentionally through dogfooding (decision 2026-06-08);
/// remove (and revert the call sites back to `NSLog`) during sub-project #15
/// Polish — NOT at the sp/14 merge.
enum PairDiagLog {
    private static let key = "duet.pairDiagLog.v1"
    private static let maxLines = 400
    private static let lock = NSLock()

    /// Emit a diagnostic line: unified log (NSLog) + durable ring buffer.
    static func log(_ message: String) {
        NSLog("%@", message)
        let stamp = Date().formatted(date: .omitted, time: .standard)
        lock.lock(); defer { lock.unlock() }
        var lines = UserDefaults.standard.stringArray(forKey: key) ?? []
        lines.append("\(stamp)  \(message)")
        if lines.count > maxLines { lines.removeFirst(lines.count - maxLines) }
        UserDefaults.standard.set(lines, forKey: key)
    }

    /// All captured lines, oldest first.
    static func dump() -> [String] {
        lock.lock(); defer { lock.unlock() }
        return UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    static func clear() {
        lock.lock(); defer { lock.unlock() }
        UserDefaults.standard.removeObject(forKey: key)
    }
}
