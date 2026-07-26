@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct SharedDataPurgeTests {
    @Test func purgeDeletesSharedRowsAndSnapshot() throws {
        let ctx = try makePairingContext()   // fresh, empty (registers Partnership, Message, Expense)
        PartnershipSnapshot.clear()
        let p = Partnership(); p.pairingStatusRaw = PairingStatus.active.rawValue; p.myPublicKey = Data([1]); ctx.insert(p)
        let m = Message(); ctx.insert(m)
        let e = Expense(); ctx.insert(e)
        try ctx.save()
        PartnershipSnapshot.save(p)
        #expect(try ctx.fetch(FetchDescriptor<Partnership>()).count == 1)

        SharedDataPurge.purgeLocal(context: ctx, keychain: FakeKeychain())

        #expect(try ctx.fetch(FetchDescriptor<Partnership>()).isEmpty)
        #expect(try ctx.fetch(FetchDescriptor<Message>()).isEmpty)
        #expect(try ctx.fetch(FetchDescriptor<Expense>()).isEmpty)
        #expect(PartnershipSnapshot.load() == nil)
    }
}
