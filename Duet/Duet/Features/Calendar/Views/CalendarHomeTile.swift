import SwiftData
import SwiftUI

// MARK: - Testable helper

enum CalendarHomeTileContent {
    case annualToday(title: String)
    case eventToday(event: CalendarEvent)
    case upcomingEvent(event: CalendarEvent)
    case empty
}

enum CalendarHomeTileHelper {
    static func content(events: [CalendarEvent], now: Date = Date()) -> CalendarHomeTileContent {
        let cal = Calendar.current
        let todayComps = cal.dateComponents([.month, .day], from: now)

        // Priority 1: annual event whose month+day matches today
        if let annual = events.first(where: { event in
            guard event.repeatsYearly else { return false }
            let comps = cal.dateComponents([.month, .day], from: event.startDate)
            return comps.month == todayComps.month && comps.day == todayComps.day
        }) {
            return .annualToday(title: annual.title)
        }

        // Priority 2: next non-annual event later today
        let startOfDay = cal.startOfDay(for: now)
        let endOfDay = cal.date(byAdding: .day, value: 1, to: startOfDay) ?? now.addingTimeInterval(86400)
        if let todayEvent = events
            .filter({ !$0.repeatsYearly && $0.startDate >= now && $0.startDate < endOfDay })
            .sorted(by: { $0.startDate < $1.startDate })
            .first {
            return .eventToday(event: todayEvent)
        }

        // Priority 3: upcoming within 14 days
        let cutoff = cal.date(byAdding: .day, value: 14, to: now) ?? now.addingTimeInterval(14 * 86400)
        if let upcoming = events
            .filter({ !$0.repeatsYearly && $0.startDate > now && $0.startDate <= cutoff })
            .sorted(by: { $0.startDate < $1.startDate })
            .first {
            return .upcomingEvent(event: upcoming)
        }

        return .empty
    }
}

// MARK: - Home tile view

struct CalendarHomeTile: View {
    @Query private var events: [CalendarEvent]

    private var tileContent: CalendarHomeTileContent {
        CalendarHomeTileHelper.content(events: events)
    }

    var body: some View {
        HStack(spacing: DSpacing.m) {
            Image(systemName: "calendar")
                .font(.system(size: 22))
                .foregroundStyle(DColor.Brand.primary)
                .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: DSpacing.xxs) {
                Text("Calendar")
                    .font(DType.caption)
                    .foregroundStyle(DColor.Text.secondary)
                tileBodyText
            }

            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DColor.Text.secondary)
        }
        .padding(DSpacing.m)
        .background(DColor.Surface.card)
        .clipShape(RoundedRectangle(cornerRadius: DRadius.md, style: .continuous))
        .dShadow(DShadow.low)
    }

    @ViewBuilder
    private var tileBodyText: some View {
        switch tileContent {
        case .annualToday(let title):
            Text("★ Today: \(title)")
                .font(DType.subheadline)
                .foregroundStyle(.purple)
        case .eventToday(let event):
            Text(event.title)
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.primary)
            Text("Today · \(event.startDate.formatted(date: .omitted, time: .shortened))")
                .font(DType.caption)
                .foregroundStyle(DColor.Text.secondary)
        case .upcomingEvent(let event):
            Text(event.title)
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.primary)
            Text("\(event.startDate.formatted(.dateTime.weekday(.wide))) · \(event.startDate.formatted(date: .omitted, time: .shortened))")
                .font(DType.caption)
                .foregroundStyle(DColor.Text.secondary)
        case .empty:
            Text("No upcoming events")
                .font(DType.subheadline)
                .foregroundStyle(DColor.Text.secondary)
        }
    }
}
