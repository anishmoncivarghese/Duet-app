// Duet/Duet/Duet/Features/Friction/Services/FrictionNotificationService.swift
import Foundation
import UserNotifications

enum FrictionNotificationService {
    private static let firedKey = "friction.firedNotifIDs"

    /// Called once per upserted conflict from the coordinator's sync handler.
    /// The `previously*` flags describe local state BEFORE this upsert, so we can
    /// detect partner-caused transitions. Only fires for changes the PARTNER made.
    static func handle(env: ConflictEnvelope,
                       previouslyExisted: Bool,
                       previouslyHadPartnerSide: Bool,
                       previouslyResolved: Bool,
                       myUserID: String,
                       partnerName: String) {
        var fired = Set(UserDefaults.standard.stringArray(forKey: firedKey) ?? [])

        // 1. New conflict authored by the partner -> "add your side"
        if !previouslyExisted, env.p1AuthorID != myUserID, !env.p1AuthorID.isEmpty {
            post(id: "friction-new-\(env.id.uuidString)",
                 title: "\(partnerName) logged a conflict",
                 body: "Add your side to '\(env.title)'.", fired: &fired)
        }
        // 2. Partner just filled their slot (slot2 newly non-empty, authored by partner)
        let partnerSideNow = !(env.p2Text ?? "").isEmpty
        if previouslyExisted, !previouslyHadPartnerSide, partnerSideNow,
           let author = env.p2AuthorID, author != myUserID, !author.isEmpty {
            post(id: "friction-side-\(env.id.uuidString)",
                 title: "\(partnerName) added their side",
                 body: "'\(env.title)'", fired: &fired)
        }
        // 3. Partner resolved it
        let resolvedNow = ConflictStatus(rawValue: env.statusRaw) == .resolved
        if !previouslyResolved, resolvedNow,
           let resolver = env.resolvedByID, resolver != myUserID, !resolver.isEmpty {
            post(id: "friction-resolved-\(env.id.uuidString)",
                 title: "\(partnerName) marked it resolved",
                 body: "'\(env.title)'", fired: &fired)
        }
        UserDefaults.standard.set(Array(fired), forKey: firedKey)
    }

    private static func post(id: String, title: String, body: String, fired: inout Set<String>) {
        guard !fired.contains(id) else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
        fired.insert(id)
    }
}
