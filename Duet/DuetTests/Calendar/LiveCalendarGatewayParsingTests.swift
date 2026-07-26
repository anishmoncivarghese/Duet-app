import CloudKit
import Testing
@testable import Duet

@Suite("LiveCalendarGateway parsing")
struct LiveCalendarGatewayParsingTests {

    @Test func gatewayAcceptsBothRecordTypes() {
        #expect(LiveCalendarGateway.isCalendarRecordType("CD_CalendarEvent"))
        #expect(LiveCalendarGateway.isCalendarRecordType("DuetCalendarEvent"))
        #expect(!LiveCalendarGateway.isCalendarRecordType("CD_RewardItem"))
    }

    @Test func envelopeParsesLegacyAndNewRecordTypes() {
        let zone = CKRecordZone.ID(zoneName: "Duet", ownerName: CKCurrentUserDefaultName)
        for type in ["CD_CalendarEvent", "DuetCalendarEvent"] {
            let id = UUID()
            let rec = CKRecord(recordType: type,
                               recordID: CKRecord.ID(recordName: id.uuidString, zoneID: zone))
            rec["id"] = id.uuidString as NSString
            rec["title"] = "Swimming" as NSString
            rec["startDate"] = Date(timeIntervalSince1970: 1_000) as NSDate
            rec["endDate"] = Date(timeIntervalSince1970: 2_000) as NSDate
            rec["createdAt"] = Date(timeIntervalSince1970: 500) as NSDate
            let env = LiveCalendarGateway.envelope(from: rec)
            #expect(env?.id == id)
            #expect(env?.title == "Swimming")
        }
    }
}
