// Duet/DuetTests/Fixtures/SpyMessagePingGateway.swift
@testable import Duet
import Foundation

/// Records ping writes + subscription registrations for assertions in tests.
actor SpyMessagePingGateway: MessagePingGateway {
    private(set) var writes: [(env: MessagePingEnv, slot: String)] = []
    private(set) var subscribedSlots: [String] = []

    func writePing(_ env: MessagePingEnv, toSlot slotKey: String) async throws {
        writes.append((env, slotKey))
    }

    func ensurePingSubscription(slotKey: String) async throws {
        subscribedSlots.append(slotKey)
    }
}
