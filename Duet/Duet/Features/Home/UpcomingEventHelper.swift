import Foundation

/// Picks the event shown on the Home "Upcoming" carousel card. Pure and clock-injectable
/// so the past-event bug (a 6:30 PM event still "Upcoming" at 8:51 PM — 2026-07-03) stays
/// covered by tests.
enum UpcomingEventHelper {
    static func nextUpcomingEvent(in events: [CalendarEvent], now: Date = Date()) -> CalendarEvent? {
        events
            .filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .filter { effectiveEnd(of: $0) > now }
            .min { $0.startDate < $1.startDate }
    }

    /// When an event stops being "current": all-day events last through the end of their
    /// final day; timed events last until they end (zero-length events end at their start).
    static func effectiveEnd(of event: CalendarEvent) -> Date {
        let latest = max(event.endDate, event.startDate)
        guard event.isAllDay else { return latest }
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: latest)
        return cal.date(byAdding: .day, value: 1, to: dayStart) ?? latest
    }
}
