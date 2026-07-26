// Duet/Duet/DuetTests/Journal/JournalEntryModelTests.swift
@testable import Duet
import Foundation
import SwiftData
import Testing

@MainActor
struct JournalEntryModelTests {

    private func makeContext() throws -> ModelContext {
        let ctx = sharedJournalTestContainer.mainContext
        try ctx.fetch(FetchDescriptor<JournalEntry>()).forEach { ctx.delete($0) }
        try ctx.save()
        return ctx
    }

    @Test func isEditable_trueWhenCreatedToday() throws {
        let ctx = try makeContext()
        let entry = JournalEntry()
        entry.createdAt = Date()
        ctx.insert(entry)
        #expect(entry.isEditable == true)
    }

    @Test func isEditable_falseWhenCreatedYesterday() throws {
        let ctx = try makeContext()
        let entry = JournalEntry()
        entry.createdAt = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        ctx.insert(entry)
        #expect(entry.isEditable == false)
    }

    @Test func isRetroactive_falseWhenCreatedAndEntryOnSameDay() throws {
        let ctx = try makeContext()
        let entry = JournalEntry()
        let today = Calendar.current.startOfDay(for: Date())
        entry.createdAt = Date()
        entry.entryDate = today
        ctx.insert(entry)
        #expect(entry.isRetroactive == false)
    }

    @Test func isRetroactive_trueWhenCreatedOnDifferentDay() throws {
        let ctx = try makeContext()
        let entry = JournalEntry()
        entry.createdAt = Date()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        entry.entryDate = Calendar.current.startOfDay(for: yesterday)
        ctx.insert(entry)
        #expect(entry.isRetroactive == true)
    }

    @Test func mood_nilWhenMoodRawEmpty() throws {
        let ctx = try makeContext()
        let entry = JournalEntry()
        entry.moodRaw = ""
        ctx.insert(entry)
        #expect(entry.mood == nil)
    }

    @Test func mood_happyWhenMoodRawHappy() throws {
        let ctx = try makeContext()
        let entry = JournalEntry()
        entry.moodRaw = "happy"
        ctx.insert(entry)
        #expect(entry.mood == .happy)
        #expect(entry.mood?.emoji == "😊")
    }

    @Test func moodAllCasesHaveEmoji() {
        for mood in Mood.allCases {
            #expect(!mood.emoji.isEmpty)
        }
    }
}
