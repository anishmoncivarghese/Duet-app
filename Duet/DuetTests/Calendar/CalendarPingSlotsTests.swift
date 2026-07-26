import Testing
@testable import Duet

struct CalendarPingSlotsTests {
    @Test func partnerAWritesToBAndListensToA() {
        #expect(CalendarPingSlots.mySlot(iAmPartnerA: true, zoneOwner: "OWNER") == "duet-calping-a-OWNER")
        #expect(CalendarPingSlots.partnerSlot(iAmPartnerA: true, zoneOwner: "OWNER") == "duet-calping-b-OWNER")
    }
    @Test func partnerBWritesToAAndListensToB() {
        #expect(CalendarPingSlots.mySlot(iAmPartnerA: false, zoneOwner: "OWNER") == "duet-calping-b-OWNER")
        #expect(CalendarPingSlots.partnerSlot(iAmPartnerA: false, zoneOwner: "OWNER") == "duet-calping-a-OWNER")
    }
}
