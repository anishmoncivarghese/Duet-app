import SwiftData
import Testing

@testable import Duet

@MainActor
struct DataStackTests {
    @Test func inMemoryContainerLoads() throws {
        let container = try DataStack.makeContainer(inMemory: true)
        // Confirm the main context is usable by performing a fetch (proves container loaded)
        let results = try container.mainContext.fetch(FetchDescriptor<Partnership>())
        #expect(results.isEmpty)
    }

    @Test func partnershipSchemaRoundTrips() throws {
        let container = try DataStack.makeContainer(inMemory: true)
        let ctx = container.mainContext
        ctx.insert(Partnership(partnerADisplayName: "B"))
        try ctx.save()
        let all = try ctx.fetch(FetchDescriptor<Partnership>())
        #expect(all.count == 1)
    }
}
