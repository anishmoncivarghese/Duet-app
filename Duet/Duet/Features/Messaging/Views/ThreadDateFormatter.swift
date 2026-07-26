import Foundation

enum ThreadDateFormatter {
    static func string(for date: Date, now: Date = .now, cal: Calendar = .current) -> String {
        if cal.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)  // "2:45 PM"
        }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        if let days = cal.dateComponents([.day], from: date, to: now).day, days < 7 {
            return date.formatted(.dateTime.weekday(.abbreviated))   // "Mon"
        }
        if cal.isDate(date, equalTo: now, toGranularity: .year) {
            return date.formatted(.dateTime.month(.abbreviated).day())  // "May 1"
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}
