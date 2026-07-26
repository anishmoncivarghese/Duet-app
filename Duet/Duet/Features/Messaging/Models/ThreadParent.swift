import Foundation

enum ThreadParent: Equatable, Sendable {
    case standalone
    case memory(UUID)
    case rule(UUID)
    // future: .chore(UUID), .meal(UUID), .listItem(UUID)

    init(kind: String, id: UUID?) {
        switch kind {
        case ThreadParentKind.memory.rawValue:
            if let id { self = .memory(id) } else { self = .standalone }
        case ThreadParentKind.rule.rawValue:
            if let id { self = .rule(id) } else { self = .standalone }
        case ThreadParentKind.standalone.rawValue:
            self = .standalone
        default:
            self = .standalone
        }
    }

    func toRaw() -> (kind: String, id: UUID?) {
        switch self {
        case .standalone: return (ThreadParentKind.standalone.rawValue, nil)
        case .memory(let id): return (ThreadParentKind.memory.rawValue, id)
        case .rule(let id): return (ThreadParentKind.rule.rawValue, id)
        }
    }
}
