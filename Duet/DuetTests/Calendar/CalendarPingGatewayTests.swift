// Duet/DuetTests/Calendar/CalendarPingGatewayTests.swift
import Testing
import Foundation
@testable import Duet

struct CalendarPingGatewayTests {
    @Test func inMemoryGatewayRecordsWriteAndSubscribe() async throws {
        let gw = InMemoryCalendarPingGateway()
        try await gw.ensurePingSubscription(slotKey: "duet-calping-b-owner")
        try await gw.writePing(.init(adderDisplayName: "Anish", sentAt: Date()),
                               toSlot: "duet-calping-b-owner")
        #expect(gw.subscribedSlots == ["duet-calping-b-owner"])
        #expect(gw.writtenSlots == ["duet-calping-b-owner"])
        #expect(gw.lastPing?.adderDisplayName == "Anish")
    }
    @Test func liveGatewayExposesRecordType() {
        #expect(LiveCalendarPingGateway.recordType == "CD_CalendarPing")
    }
}
