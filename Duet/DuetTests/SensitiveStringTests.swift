@testable import Duet
import Foundation
import Testing

struct SensitiveStringTests {
    @Test func roundTripsPlainValue() {
        let wrapped = SensitiveString("hello world")
        #expect(wrapped.value == "hello world")
    }

    @Test func encodesAsStringToJSON() throws {
        struct Holder: Codable {
            var secret: SensitiveString
        }
        let holder = Holder(secret: SensitiveString("x"))
        let json = try JSONEncoder().encode(holder)
        let text = String(data: json, encoding: .utf8)
        #expect(text == #"{"secret":"x"}"#)
    }

    @Test func decodesFromPlainString() throws {
        let json = Data(#"{"secret":"hi"}"#.utf8)
        struct Holder: Codable {
            var secret: SensitiveString
        }
        let holder = try JSONDecoder().decode(Holder.self, from: json)
        #expect(holder.secret.value == "hi")
    }

    @Test func equatableByValue() {
        #expect(SensitiveString("a") == SensitiveString("a"))
        #expect(SensitiveString("a") != SensitiveString("b"))
    }
}
