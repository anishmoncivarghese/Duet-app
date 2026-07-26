import EventKit
import Foundation
import SwiftData

enum CalendarExportService {

    static let identifiersKey = "cal.ekIdentifiers"
    static let enabledKey = "cal.ekSyncEnabled"
    private static let calendarTitle = "Duet"

    // MARK: - UserDefaults identifier store (device-local, NOT synced to CloudKit)

    static func identifier(for eventID: UUID, in defaults: UserDefaults = .standard) -> String? {
        let dict = defaults.dictionary(forKey: identifiersKey) as? [String: String] ?? [:]
        return dict[eventID.uuidString]
    }

    static func storeIdentifier(_ id: String, for eventID: UUID, in defaults: UserDefaults = .standard) {
        var dict = defaults.dictionary(forKey: identifiersKey) as? [String: String] ?? [:]
        dict[eventID.uuidString] = id
        defaults.set(dict, forKey: identifiersKey)
    }

    static func removeIdentifier(for eventID: UUID, in defaults: UserDefaults = .standard) {
        var dict = defaults.dictionary(forKey: identifiersKey) as? [String: String] ?? [:]
        dict.removeValue(forKey: eventID.uuidString)
        defaults.set(dict, forKey: identifiersKey)
    }

    static func clearAllIdentifiers(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: identifiersKey)
    }

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: enabledKey)
    }

    // MARK: - Duet notes marker (for duplicate detection in exportAll)

    static func duetMarker(for eventID: UUID) -> String {
        "\n\nDuet:\(eventID.uuidString)"
    }

    static func extractDuetID(from notes: String?) -> UUID? {
        guard let notes,
              let range = notes.range(of: "Duet:") else { return nil }
        let tail = String(notes[range.upperBound...])
        let uuidString = tail.components(separatedBy: .newlines).first ?? ""
        return UUID(uuidString: uuidString)
    }

    // MARK: - Enable / disable

    static func enable(context: ModelContext) async throws {
        let store = EKEventStore()
        try await store.requestFullAccessToEvents()
        UserDefaults.standard.set(true, forKey: enabledKey)
        let cal = findOrCreateDuetCalendar(in: store)
        let events = try context.fetch(FetchDescriptor<CalendarEvent>())
        try exportAll(events: events, calendar: cal, store: store)
    }

    static func disable(context: ModelContext) async throws {
        let store = EKEventStore()
        try await store.requestFullAccessToEvents()
        UserDefaults.standard.set(false, forKey: enabledKey)
        if let cal = store.calendars(for: .event).first(where: { $0.title == calendarTitle }) {
            try store.removeCalendar(cal, commit: true)
        }
        clearAllIdentifiers()
    }

    // MARK: - Per-event operations

    static func export(_ event: CalendarEvent) async throws {
        guard isEnabled() else { return }
        let store = EKEventStore()
        try await store.requestFullAccessToEvents()
        let cal = findOrCreateDuetCalendar(in: store)
        try exportSingle(event, calendar: cal, store: store)
    }

    static func remove(eventID: UUID) async throws {
        guard isEnabled() else { return }
        guard let ekID = identifier(for: eventID) else { return }
        let store = EKEventStore()
        try await store.requestFullAccessToEvents()
        if let ek = store.event(withIdentifier: ekID) {
            try store.remove(ek, span: .thisEvent, commit: true)
        }
        removeIdentifier(for: eventID)
    }

    // MARK: - Private helpers

    private static func findOrCreateDuetCalendar(in store: EKEventStore) -> EKCalendar {
        if let cal = store.calendars(for: .event).first(where: { $0.title == calendarTitle }) {
            return cal
        }
        let cal = EKCalendar(for: .event, eventStore: store)
        cal.title = calendarTitle
        let source = store.defaultCalendarForNewEvents?.source
            ?? store.sources.first(where: { $0.sourceType == .local })
            ?? store.sources.first
        if let source { cal.source = source }
        try? store.saveCalendar(cal, commit: true)
        return cal
    }

    private static func exportAll(events: [CalendarEvent], calendar: EKCalendar, store: EKEventStore) throws {
        let predicate = store.predicateForEvents(withStart: .distantPast, end: .distantFuture, calendars: [calendar])
        let existing = store.events(matching: predicate)
        var existingByDuetID: [UUID: EKEvent] = [:]
        for ek in existing {
            if let id = extractDuetID(from: ek.notes) { existingByDuetID[id] = ek }
        }
        for event in events {
            if let ek = existingByDuetID[event.id] {
                updateEKEvent(ek, from: event)
                try store.save(ek, span: .thisEvent, commit: false)
                storeIdentifier(ek.eventIdentifier, for: event.id)
            } else {
                try exportSingle(event, calendar: calendar, store: store)
            }
        }
        try store.commit()
    }

    private static func exportSingle(_ event: CalendarEvent, calendar: EKCalendar, store: EKEventStore) throws {
        let ek: EKEvent
        if let ekID = identifier(for: event.id), let existing = store.event(withIdentifier: ekID) {
            ek = existing
        } else {
            ek = EKEvent(eventStore: store)
            ek.calendar = calendar
        }
        updateEKEvent(ek, from: event)
        try store.save(ek, span: .thisEvent, commit: true)
        storeIdentifier(ek.eventIdentifier, for: event.id)
    }

    private static func updateEKEvent(_ ek: EKEvent, from event: CalendarEvent) {
        ek.title = event.title
        ek.startDate = event.startDate
        ek.endDate = event.endDate
        ek.isAllDay = event.isAllDay
        ek.location = event.location.isEmpty ? nil : event.location
        let baseNote = event.note.isEmpty ? "" : event.note
        ek.notes = baseNote + duetMarker(for: event.id)
        if event.repeatsYearly {
            ek.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .yearly, interval: 1, end: nil)]
        } else {
            ek.recurrenceRules = nil
        }
        ek.alarms = event.reminderMinutesBefore >= 0
            ? [EKAlarm(relativeOffset: -Double(event.reminderMinutesBefore) * 60)]
            : []
    }
}
