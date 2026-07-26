import Foundation
import SwiftData

@Model final class CalendarEvent {
    var id: UUID = UUID()
    var title: String = ""
    var startDate: Date = Date()
    var endDate: Date = Date()
    var isAllDay: Bool = false
    var repeatsYearly: Bool = false
    var location: String = ""
    var note: String = ""
    var addedByUserID: String = ""
    var addedByName: String = ""
    var reminderMinutesBefore: Int = -1
    var createdAt: Date = Date()

    init() {}
}
