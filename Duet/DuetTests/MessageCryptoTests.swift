@testable import Duet
import CryptoKit
import Foundation
import Testing

struct MessageCryptoTests {
    @Test func keypairGenProducesDistinctKeys() {
        let a = MessageCrypto.generateKeypair()
        let b = MessageCrypto.generateKeypair()
        #expect(a.publicKey.rawRepresentation != b.publicKey.rawRepresentation)
    }

    @Test func ecdhIsSymmetric() throws {
        let alice = MessageCrypto.generateKeypair()
        let bob = MessageCrypto.generateKeypair()
        let ab = try MessageCrypto.deriveSymmetricKey(myPrivate: alice, partnerPublic: bob.publicKey)
        let ba = try MessageCrypto.deriveSymmetricKey(myPrivate: bob, partnerPublic: alice.publicKey)
        #expect(ab.withUnsafeBytes { Data($0) } == ba.withUnsafeBytes { Data($0) })
    }

    @Test func sealAndOpenRoundTrip() throws {
        let alice = MessageCrypto.generateKeypair()
        let bob = MessageCrypto.generateKeypair()
        let key = try MessageCrypto.deriveSymmetricKey(myPrivate: alice, partnerPublic: bob.publicKey)
        let plaintext = "hello there".data(using: .utf8)!
        let (ct, nonce) = try MessageCrypto.seal(plaintext, using: key)
        let plain = try MessageCrypto.open(ciphertext: ct, nonce: nonce, using: key)
        #expect(plain == plaintext)
    }

    @Test func openWithWrongKeyThrows() throws {
        let alice = MessageCrypto.generateKeypair()
        let bob = MessageCrypto.generateKeypair()
        let mallory = MessageCrypto.generateKeypair()
        let aliceKey = try MessageCrypto.deriveSymmetricKey(myPrivate: alice, partnerPublic: bob.publicKey)
        let malloryKey = try MessageCrypto.deriveSymmetricKey(myPrivate: mallory, partnerPublic: bob.publicKey)
        let (ct, nonce) = try MessageCrypto.seal(Data([0x42]), using: aliceKey)
        #expect(throws: (any Error).self) {
            _ = try MessageCrypto.open(ciphertext: ct, nonce: nonce, using: malloryKey)
        }
    }
}
