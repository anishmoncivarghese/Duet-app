import Testing
@testable import Duet

struct CloudKitSchemaManifestTests {
    @Test func manifestContainsCalendarEventType() {
        #expect(CloudKitSchemaManifest.customRecordTypes.contains("DuetCalendarEvent"))
    }
    @Test func manifestContainsKnownTypes() {
        for t in ["CD_MessagePing", "CD_PartnerLocation", "CD_PointsLedgerEntry"] {
            #expect(CloudKitSchemaManifest.customRecordTypes.contains(t))
        }
    }
}
