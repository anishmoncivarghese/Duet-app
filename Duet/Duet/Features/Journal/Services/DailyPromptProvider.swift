import Foundation

enum DailyPromptProvider {
    private static let prompts: [String] = [
        "What made you smile today?",
        "What's one thing you're grateful for right now?",
        "Describe a moment from today in detail.",
        "What challenged you today, and how did you handle it?",
        "What are you looking forward to tomorrow?",
        "What did you and your partner do together today?",
        "How did you feel when you woke up this morning?",
        "What's something small that made a big difference today?",
        "What did you learn today?",
        "What's been on your mind lately?",
        "Describe the best part of your day.",
        "What would you do differently today if you could?",
        "What kind of energy did you bring to today?",
        "What made today feel meaningful?",
        "What surprised you today?",
        "How did you take care of yourself today?",
        "What's a memory from today you want to hold onto?",
        "What emotions came up for you today?",
        "How did you connect with your partner today?",
        "What's weighing on you right now?",
        "What felt easy today? What felt hard?",
        "What did you create or contribute today?",
        "What are you proud of from today?",
        "How did today compare to what you expected?",
        "What do you wish you'd said or done differently?",
        "What conversation stood out to you today?",
        "What does home feel like to you right now?",
        "What do you need more of in your life?",
        "What song or sound describes today?",
        "What would today look like as a colour?",
    ]

    static func prompt(for date: Date) -> String {
        let dayOfYear = Calendar.current.ordinality(of: .day, in: .year, for: date) ?? 1
        return prompts[(dayOfYear - 1) % prompts.count]
    }

    static func isDismissed(for date: Date) -> Bool {
        let key = "duet.journal.dismissedPromptDate"
        guard let stored = UserDefaults.standard.string(forKey: key) else { return false }
        return stored == isoDateString(for: date)
    }

    static func dismiss(for date: Date) {
        UserDefaults.standard.set(isoDateString(for: date), forKey: "duet.journal.dismissedPromptDate")
    }

    private static func isoDateString(for date: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone.current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year!, comps.month!, comps.day!)
    }
}
