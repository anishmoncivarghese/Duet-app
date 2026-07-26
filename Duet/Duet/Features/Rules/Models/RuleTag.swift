import Foundation

enum RuleTag: String, Codable, CaseIterable, Sendable {
    case chores, money, conflict, communication, family, intimacy, misc

    var displayName: String {
        switch self {
        case .chores: "Chores"
        case .money: "Money"
        case .conflict: "Conflict"
        case .communication: "Communication"
        case .family: "Family"
        case .intimacy: "Intimacy"
        case .misc: "Misc"
        }
    }
}
