import Foundation

enum RuleVersionState: String, Codable, CaseIterable, Sendable {
    case active
    case superseded
}
