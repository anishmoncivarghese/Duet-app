import SwiftUI

// MARK: - Data types

struct EventPill: Identifiable {
    let id: UUID
    let title: String
    let color: Color
    let isAnnual: Bool
}

// MARK: - Pure helper (testable)

enum CalendarGridHelper {

    static func pillsForDay(
        _ date: Date,
        events: [CalendarEvent],
        myUserID: String
    ) -> (pills: [EventPill], overflowCount: Int) {
        let cal = Calendar.current
        // Ghost rows (mirror-imported: blank title AND no creator) are kept in the store
        // but never rendered (spec Fix B) — without this they'd show as blank pills.
        // Same-id duplicate rows (mirror-reset artifacts) render once — display-deduped,
        // never deleted (issues.md 2026-07-05; also keeps ForEach ids unique).
        var seen = Set<UUID>()
        let visible = events.filter { event in
            !(event.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
              event.addedByUserID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            && seen.insert(event.id).inserted
        }
        let dayEvents = visible.filter { event in
            if event.repeatsYearly {
                let eventComps = cal.dateComponents([.month, .day], from: event.startDate)
                let dateComps = cal.dateComponents([.month, .day], from: date)
                return eventComps.month == dateComps.month && eventComps.day == dateComps.day
            }
            return cal.isDate(event.startDate, inSameDayAs: date)
        }
        let sorted = dayEvents.sorted { a, b in
            if a.repeatsYearly != b.repeatsYearly { return a.repeatsYearly }
            if a.isAllDay != b.isAllDay { return a.isAllDay }
            return a.startDate < b.startDate
        }
        let all: [EventPill] = sorted.map { event in
            let color: Color = event.repeatsYearly ? .purple
                : (event.addedByUserID == myUserID ? .blue : .pink)
            return EventPill(
                id: event.id,
                title: event.repeatsYearly ? "★ \(event.title)" : event.title,
                color: color,
                isAnnual: event.repeatsYearly
            )
        }
        guard all.count > 2 else { return (all, 0) }
        return (Array(all.prefix(1)), all.count - 1)
    }
}

// MARK: - Month grid view

struct CalendarMonthGrid: View {
    let displayMonth: Date        // any Date within the target month
    let events: [CalendarEvent]
    let myUserID: String
    let onSelectDate: (Date) -> Void
    let onTapAdd: () -> Void
    var journalDates: Set<Date> = []

    private let calendar = Calendar.current
    private var dayLabels: [String] {
        let labels = ["S", "M", "T", "W", "T", "F", "S"]
        let shift = (calendar.firstWeekday - 1 + 7) % 7
        return Array(labels[shift...] + labels[..<shift])
    }

    private var monthDates: [Date?] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayMonth),
              let firstWeekday = calendar.dateComponents([.weekday], from: monthInterval.start).weekday
        else { return [] }
        let leadingBlanks = (firstWeekday - calendar.firstWeekday + 7) % 7
        var dates: [Date?] = Array(repeating: nil, count: leadingBlanks)
        var current = monthInterval.start
        while current < monthInterval.end {
            dates.append(current)
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
            current = next
        }
        return dates
    }

    private var weeks: [[Date?]] {
        var result: [[Date?]] = []
        var week: [Date?] = []
        for date in monthDates {
            week.append(date)
            if week.count == 7 {
                result.append(week)
                week = []
            }
        }
        if !week.isEmpty {
            while week.count < 7 { week.append(nil) }
            result.append(week)
        }
        return result
    }

    var body: some View {
        VStack(spacing: 0) {
            // Day-of-week header
            HStack(spacing: 0) {
                ForEach(dayLabels, id: \.self) { label in
                    Text(label)
                        .font(DType.caption)
                        .foregroundStyle(DColor.Text.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, DSpacing.xs)

            // Week rows — each expands equally to fill remaining height
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, date in
                        if let date {
                            DayCell(
                                date: date,
                                pills: CalendarGridHelper.pillsForDay(date, events: events, myUserID: myUserID),
                                isToday: calendar.isDateInToday(date),
                                hasJournalEntry: journalDates.contains(calendar.startOfDay(for: date)),
                                onTap: { onSelectDate(date) }
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Day cell

private struct DayCell: View {
    let date: Date
    let pills: (pills: [EventPill], overflowCount: Int)
    let isToday: Bool
    var hasJournalEntry: Bool = false
    let onTap: () -> Void

    private let calendar = Calendar.current

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 2) {
                // Date number
                HStack {
                    Spacer()
                    ZStack {
                        if isToday {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 24, height: 24)
                        }
                        Text("\(calendar.component(.day, from: date))")
                            .font(DType.caption)
                            .fontWeight(isToday ? .bold : .regular)
                            .foregroundStyle(isToday ? .white : DColor.Text.primary)
                    }
                    Spacer()
                }

                // Event pills
                ForEach(pills.pills) { pill in
                    Text(pill.title)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(pill.color, in: RoundedRectangle(cornerRadius: 3))
                }

                if pills.overflowCount > 0 {
                    Text("+\(pills.overflowCount) more")
                        .font(.system(size: 9))
                        .foregroundStyle(DColor.Text.secondary)
                        .padding(.horizontal, 4)
                }

                // Journal entry indicator
                if hasJournalEntry {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(red: 1.0, green: 0.624, blue: 0.039)) // #FF9F0A amber
                        .frame(width: 4, height: 4)
                } else {
                    Color.clear.frame(width: 4, height: 4) // preserve layout height
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .buttonStyle(.plain)
    }
}
