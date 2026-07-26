import Foundation

enum ThreadParentKind: String, Codable, Sendable, CaseIterable {
    case standalone
    case memory
    case rule
}
