import CryptoKit
import Foundation

struct ManualCode: Equatable, Sendable {
    let value: String

    /// 30-char alphabet: Crockford base-32 (digits + letters minus I/L/O/U)
    /// with 0 and 1 additionally removed to avoid visual confusion with O/I.
    static let alphabet: [Character] = Array("23456789ABCDEFGHJKMNPQRSTVWXYZ")

    static func derive(from shareURL: URL) -> ManualCode {
        let data = Data(shareURL.absoluteString.utf8)
        let digest = SHA256.hash(data: data)
        let bytes = Array(digest)
        var chars: [Character] = []
        chars.reserveCapacity(PairingConstants.manualCodeLength)
        let radix = alphabet.count
        for idx in 0..<PairingConstants.manualCodeLength {
            let pair = (Int(bytes[idx * 2]) << 8) | Int(bytes[idx * 2 + 1])
            chars.append(alphabet[pair % radix])
        }
        return ManualCode(value: String(chars))
    }
}

extension ManualCode {
    /// Normalizes user input: uppercases, strips whitespace/dashes,
    /// and silently removes characters that are not in the alphabet.
    static func normalize(_ raw: String) -> String {
        let allowed = Set(alphabet)
        return String(raw.uppercased().filter { allowed.contains($0) })
    }
}
