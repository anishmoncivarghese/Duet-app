// Duet/Duet/Duet/Features/Rewards/Services/RewardsNotificationService.swift
import Foundation
import UserNotifications

enum RewardsNotificationService {
    private static let firedKey = "rewards.firedNotifIDs"

    static func handle(env: RewardRedemptionEnvelope, previouslyExisted: Bool,
                       previouslyFulfilled: Bool, iAmPartnerA: Bool, partnerName: String) {
        var fired = Set(UserDefaults.standard.stringArray(forKey: firedKey) ?? [])

        // 1. Partner redeemed something new -> notify me (the fulfiller).
        if !previouslyExisted, env.redeemedByPartnerA != iAmPartnerA {
            let body = env.isSpecialRequest
                ? "\(partnerName) sent a Special Request: \(env.customText ?? "")"
                : "\(partnerName) redeemed '\(env.itemTitle)' (\(env.cost) pts)"
            post(id: "rewards-new-\(env.id.uuidString)", title: "New reward request", body: body, fired: &fired)
        }
        // 2. Partner fulfilled my request -> notify me (the requester).
        let fulfilledNow = RedemptionStatus(rawValue: env.statusRaw) == .fulfilled
        if previouslyExisted, !previouslyFulfilled, fulfilledNow, env.redeemedByPartnerA == iAmPartnerA {
            post(id: "rewards-fulfilled-\(env.id.uuidString)", title: "Request fulfilled",
                 body: "\(partnerName) fulfilled your '\(env.itemTitle)' request", fired: &fired)
        }
        // 3. Partner declined my request -> notify me (the requester); points are refunded.
        //    Deduped by the unique id, so it fires once when the decline syncs in.
        let declinedNow = RedemptionStatus(rawValue: env.statusRaw) == .declined
        if declinedNow, env.redeemedByPartnerA == iAmPartnerA {
            let what = env.isSpecialRequest ? "Special Request" : "'\(env.itemTitle)'"
            post(id: "rewards-declined-\(env.id.uuidString)", title: "Request declined",
                 body: "\(partnerName) declined your \(what) — your \(env.cost) pts are back.", fired: &fired)
        }
        UserDefaults.standard.set(Array(fired), forKey: firedKey)
    }

    private static func post(id: String, title: String, body: String, fired: inout Set<String>) {
        guard !fired.contains(id) else { return }
        let content = UNMutableNotificationContent()
        content.title = title; content.body = body; content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        fired.insert(id)
    }
}
