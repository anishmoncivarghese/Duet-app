// Duet/DuetTests/ChoreSweeperTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct ChoreSweeperTests {

    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: ChoreInstance.self, NudgeEvent.self, configurations: config)
    }

    @Test func photoCleanupNilsProofPhotoAfter7Days() throws {
        let container = try makeContainer()
        let instance = ChoreInstance()
        instance.completedAt = Date(timeIntervalSinceNow: -8 * 86400) // 8 days ago
        instance.proofPhotoData = Data([0x01, 0x02])
        container.mainContext.insert(instance)
        try container.mainContext.save()

        try ChoreSweeper.runPhotoCleanup(context: container.mainContext)

        #expect(instance.proofPhotoData == nil)
    }

    @Test func photoCleanupKeepsRecentPhotos() throws {
        let container = try makeContainer()
        let instance = ChoreInstance()
        instance.completedAt = Date(timeIntervalSinceNow: -2 * 86400) // 2 days ago
        instance.proofPhotoData = Data([0x01, 0x02])
        container.mainContext.insert(instance)
        try container.mainContext.save()

        try ChoreSweeper.runPhotoCleanup(context: container.mainContext)

        #expect(instance.proofPhotoData != nil)
    }

    @Test func nudgeCleanupDeletesOldEvents() throws {
        let container = try makeContainer()
        let old = NudgeEvent()
        old.sentAt = Date(timeIntervalSinceNow: -25 * 3600) // 25 hours ago
        container.mainContext.insert(old)
        let recent = NudgeEvent()
        recent.sentAt = Date(timeIntervalSinceNow: -3600) // 1 hour ago
        container.mainContext.insert(recent)
        try container.mainContext.save()

        try ChoreSweeper.runNudgeCleanup(context: container.mainContext)

        let remaining = try container.mainContext.fetch(FetchDescriptor<NudgeEvent>())
        #expect(remaining.count == 1)
        #expect(remaining[0].id == recent.id)
    }
}
