import Foundation

/// Wraps a string that WILL be encrypted in v2 via CloudKit `encryptedValues`.
/// In v1 this is a no-op passthrough. Codable shape is a raw string so the
/// v2 migration flips storage without changing on-disk JSON format.
struct SensitiveString: Codable, Equatable, Hashable, Sendable {
    var value: String

    init(_ value: String) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.value = try container.decode(String.self)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}
