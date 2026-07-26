@testable import Duet
import SwiftData
import SwiftUI
import Testing

private typealias DuetThread = Duet.Thread

@MainActor
struct ThreadListViewTests {
    @Test func pinnedStandaloneAppearsFirst() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: DuetThread.self, Memory.self, Message.self, Reaction.self,
            configurations: config
        )
        let context = container.mainContext

        let standalone = DuetThread(parentKindRaw: ThreadParentKind.standalone.rawValue, parentID: nil)
        let mem = Memory(title: "Trip to Portland")
        let memThread = DuetThread(parentKindRaw: ThreadParentKind.memory.rawValue, parentID: mem.id)
        mem.thread = memThread
        memThread.lastActivity = Date(timeIntervalSinceNow: -100)
        standalone.lastActivity = Date(timeIntervalSinceNow: -200) // older than memory
        context.insert(standalone)
        context.insert(mem)
        context.insert(memThread)
        try context.save()

        let rows = ThreadListRow.compose(
            standalone: standalone,
            memories: [(mem, memThread)]
        )
        #expect(rows.first?.kind == .standalone)
        #expect(rows.count == 2)
    }

    @Test func memoriesSortedByMostRecentActivity() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: DuetThread.self, Memory.self, Message.self, Reaction.self,
            configurations: config
        )
        let context = container.mainContext

        let standalone = DuetThread(parentKindRaw: ThreadParentKind.standalone.rawValue, parentID: nil)
        standalone.lastActivity = Date(timeIntervalSinceNow: -10)

        let memOld = Memory(title: "Older")
        let memOldThread = DuetThread(parentKindRaw: ThreadParentKind.memory.rawValue, parentID: memOld.id)
        memOldThread.lastActivity = Date(timeIntervalSinceNow: -1000)
        memOld.thread = memOldThread

        let memNew = Memory(title: "Newer")
        let memNewThread = DuetThread(parentKindRaw: ThreadParentKind.memory.rawValue, parentID: memNew.id)
        memNewThread.lastActivity = Date(timeIntervalSinceNow: -100)
        memNew.thread = memNewThread

        context.insert(standalone)
        context.insert(memOld); context.insert(memOldThread)
        context.insert(memNew); context.insert(memNewThread)
        try context.save()

        let rows = ThreadListRow.compose(
            standalone: standalone,
            memories: [(memOld, memOldThread), (memNew, memNewThread)]
        )
        #expect(rows.count == 3)
        #expect(rows.first?.kind == .standalone)
        #expect(rows[1].title == "Newer")
        #expect(rows[2].title == "Older")
    }

    @Test func composePassesMemoryEmoji() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: DuetThread.self, Memory.self, Message.self, Reaction.self,
            configurations: config
        )
        let ctx = container.mainContext
        let standalone = DuetThread(parentKindRaw: ThreadParentKind.standalone.rawValue, parentID: nil)
        let mem = Memory(title: "Beach trip", emoji: "🏖️")
        let memThread = DuetThread(parentKindRaw: ThreadParentKind.memory.rawValue, parentID: mem.id)
        mem.thread = memThread
        ctx.insert(standalone); ctx.insert(mem); ctx.insert(memThread)
        try ctx.save()

        let rows = ThreadListRow.compose(standalone: standalone, memories: [(mem, memThread)])
        #expect(rows[0].emoji == "💬")
        #expect(rows[1].emoji == "🏖️")
    }

    @Test func rowsCarryOwningThreadID() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: DuetThread.self, Memory.self, Message.self, Reaction.self,
            configurations: config
        )
        let ctx = container.mainContext
        let standalone = DuetThread(parentKindRaw: ThreadParentKind.standalone.rawValue, parentID: nil)
        let mem = Memory(title: "Planning")
        let memThread = DuetThread(parentKindRaw: ThreadParentKind.memory.rawValue, parentID: mem.id)
        mem.thread = memThread
        ctx.insert(standalone); ctx.insert(mem); ctx.insert(memThread)
        try ctx.save()

        let rows = ThreadListRow.compose(standalone: standalone, memories: [(mem, memThread)])
        // The memory row must carry the THREAD id (not the memory id) so selection
        // and active-highlight resolve against ThreadsTabView's thread-keyed state.
        #expect(rows[0].threadID == standalone.id)
        #expect(rows[1].threadID == memThread.id)
        #expect(rows[1].threadID != mem.id)
    }

    @Test func memoryRowsOmitStandalone() throws {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: DuetThread.self, Memory.self, Message.self, Reaction.self,
            configurations: config
        )
        let ctx = container.mainContext
        let mem = Memory(title: "Archived one")
        let memThread = DuetThread(parentKindRaw: ThreadParentKind.memory.rawValue, parentID: mem.id)
        mem.thread = memThread
        ctx.insert(mem); ctx.insert(memThread)
        try ctx.save()

        let rows = ThreadListRow.memoryRows([(mem, memThread)])
        #expect(rows.count == 1)
        #expect(rows[0].kind == .memory(mem.id))
        #expect(rows[0].threadID == memThread.id)
    }

    @Test func archiveStateRoundTrips() {
        let id = UUID()
        #expect(!ThreadArchiveState.isArchived(id))
        ThreadArchiveState.setArchived(id, true)
        #expect(ThreadArchiveState.isArchived(id))
        ThreadArchiveState.setArchived(id, false)
        #expect(!ThreadArchiveState.isArchived(id))
    }
}
