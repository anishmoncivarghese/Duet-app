@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct PartnershipModelTests {
    @Test func insertAndFetch() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let context = container.mainContext

        let partnership = Partnership(
            partnerADisplayName: "Alex",
            weekStartsOn: .monday
        )
        context.insert(partnership)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<Partnership>())
        #expect(fetched.count == 1)
        #expect(fetched.first?.partnerADisplayName == "Alex")
        #expect(fetched.first?.pairingStatus == .solo)
    }

    @Test func defaultsAreSane() {
        let partnership = Partnership()
        #expect(partnership.pairingStatus == .solo)
        #expect(partnership.weekStartsOn == .monday)
        #expect(partnership.partnerAId == nil)
        #expect(partnership.partnerBId == nil)
    }

    @Test func messagingFieldDefaults() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Partnership.self, configurations: config)
        let p = Partnership()
        container.mainContext.insert(p)
        try container.mainContext.save()
        #expect(p.myPublicKey == Data())
        #expect(p.partnerPublicKey == nil)
    }
}
