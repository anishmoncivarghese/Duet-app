// Duet/DuetTests/Calendar/CalendarExportServiceTests.swift
import Testing
import Foundation
@testable import Duet

@Suite("CalendarExportService")
struct CalendarExportServiceTests {

    // Each test uses a fresh UserDefaults suite to avoid state pollution
    private func makeSuite() -> UserDefaults {
        let name = "test-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    @Test func storeAndRetrieveIdentifier() {
        let defaults = makeSuite()
        let eventID = UUID()
        CalendarExportService.storeIdentifier("ek-123", for: eventID, in: defaults)
        #expect(CalendarExportService.identifier(for: eventID, in: defaults) == "ek-123")
    }

    @Test func removeIdentifier() {
        let defaults = makeSuite()
        let eventID = UUID()
        CalendarExportService.storeIdentifier("ek-456", for: eventID, in: defaults)
        CalendarExportService.removeIdentifier(for: eventID, in: defaults)
        #expect(CalendarExportService.identifier(for: eventID, in: defaults) == nil)
    }

    @Test func clearAllIdentifiers() {
        let defaults = makeSuite()
        let a = UUID(); let b = UUID()
        CalendarExportService.storeIdentifier("ek-a", for: a, in: defaults)
        CalendarExportService.storeIdentifier("ek-b", for: b, in: defaults)
        CalendarExportService.clearAllIdentifiers(in: defaults)
        #expect(CalendarExportService.identifier(for: a, in: defaults) == nil)
        #expect(CalendarExportService.identifier(for: b, in: defaults) == nil)
    }

    @Test func missingIdentifierReturnsNil() {
        let defaults = makeSuite()
        #expect(CalendarExportService.identifier(for: UUID(), in: defaults) == nil)
    }

    @Test func duetMarkerFormat() {
        let id = UUID()
        let marker = CalendarExportService.duetMarker(for: id)
        #expect(marker == "\n\nDuet:\(id.uuidString)")
    }

    @Test func extractDuetIDFromNotes() {
        let id = UUID()
        let notes = "Some note text\n\nDuet:\(id.uuidString)"
        #expect(CalendarExportService.extractDuetID(from: notes) == id)
    }

    @Test func extractDuetIDReturnsNilForNil() {
        #expect(CalendarExportService.extractDuetID(from: nil) == nil)
    }

    @Test func extractDuetIDReturnsNilForMalformed() {
        #expect(CalendarExportService.extractDuetID(from: "no marker here") == nil)
        #expect(CalendarExportService.extractDuetID(from: "\n\nDuet:not-a-uuid") == nil)
    }

    @Test func isEnabledReadsUserDefaults() {
        let defaults = makeSuite()
        #expect(CalendarExportService.isEnabled(in: defaults) == false)
        defaults.set(true, forKey: "cal.ekSyncEnabled")
        #expect(CalendarExportService.isEnabled(in: defaults) == true)
    }
}
