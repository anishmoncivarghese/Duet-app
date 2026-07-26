@testable import Duet
import Foundation
import Testing

struct DailyPromptProviderTests {

    @Test func prompt_returnsDeterministicValueForSameDate() {
        let date = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let p1 = DailyPromptProvider.prompt(for: date)
        let p2 = DailyPromptProvider.prompt(for: date)
        #expect(p1 == p2)
        #expect(!p1.isEmpty)
    }

    @Test func prompt_differsByDayOfYear() {
        let date1 = Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 1))!
        let date2 = Calendar.current.date(from: DateComponents(year: 2026, month: 5, day: 2))!
        // With 30 prompts and different days, these will differ (consecutive days guaranteed
        // to differ since 30 prompts and offset increments by 1)
        let p1 = DailyPromptProvider.prompt(for: date1)
        let p2 = DailyPromptProvider.prompt(for: date2)
        #expect(p1 != p2)
    }

    @Test func prompt_cyclesEvery30Days() {
        let base = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        let plus30 = Calendar.current.date(byAdding: .day, value: 30, to: base)!
        #expect(DailyPromptProvider.prompt(for: base) == DailyPromptProvider.prompt(for: plus30))
    }

    @Test func isDismissed_falseByDefault() {
        UserDefaults.standard.removeObject(forKey: "duet.journal.dismissedPromptDate")
        let today = Date()
        #expect(DailyPromptProvider.isDismissed(for: today) == false)
    }

    @Test func isDismissed_trueAfterDismiss() {
        let today = Date()
        DailyPromptProvider.dismiss(for: today)
        #expect(DailyPromptProvider.isDismissed(for: today) == true)
        // Cleanup
        UserDefaults.standard.removeObject(forKey: "duet.journal.dismissedPromptDate")
    }
}
