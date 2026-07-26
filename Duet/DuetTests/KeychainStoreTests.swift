@testable import Duet
import CryptoKit
import Foundation
import Testing

struct KeychainStoreTests {
    @Test func setAndGetPrivateKey() throws {
        let kc = InMemoryKeychain()
        let priv = MessageCrypto.generateKeypair()
        try kc.setPrivateKey(priv)
        let retrieved = try kc.privateKey()
        #expect(priv.rawRepresentation == retrieved.rawRepresentation)
    }

    @Test func privateKeyMissingThrows() {
        let kc = InMemoryKeychain()
        #expect(throws: KeychainStoreError.notFound) {
            _ = try kc.privateKey()
        }
    }

    @Test func setAndGetSharedKey() throws {
        let kc = InMemoryKeychain()
        let key = SymmetricKey(size: .bits256)
        let pid = UUID()
        try kc.setSharedKey(key, partnershipID: pid)
        let retrieved = try kc.sharedKey(partnershipID: pid)
        #expect(key.withUnsafeBytes { Data($0) } == retrieved.withUnsafeBytes { Data($0) })
    }

    // MARK: - Real-keychain reproduction of the App Store -25299 pairing crash

    /// Fresh-install path: solo mode writes a solo private key to the real keychain
    /// (same access group, no account/service) BEFORE pairing. Then "Show my QR" writes
    /// the pairing private key. Reproduces / guards the keychain unhandled(-25299) crash.
    @Test func pairingPrivateKeyStoreSucceedsAfterSoloKeyWritten() throws {
        let kc = KeychainStore()
        let solo = SoloKeychainStore()
        try? kc.deleteAll()
        try? solo.deleteAll()
        defer { try? kc.deleteAll(); try? solo.deleteAll() }

        // Simulate solo usage at startup (SoloCrypto.soloSession writes this).
        try solo.setPrivateKey(MessageCrypto.generateKeypair())

        // Pairing's ensureKeypairAndStamp → setPrivateKey. Must NOT throw -25299.
        try kc.setPrivateKey(MessageCrypto.generateKeypair())
        let priv = try kc.privateKey()
        #expect(!priv.rawRepresentation.isEmpty)
    }

    /// Pairing writes BOTH a private key and a shared key (different labels, same access
    /// group, no account/service). The second write must not collide with the first.
    @Test func pairingSharedKeyStoreSucceedsAfterPrivateKey() throws {
        let kc = KeychainStore()
        try? kc.deleteAll()
        defer { try? kc.deleteAll() }
        try kc.setPrivateKey(MessageCrypto.generateKeypair())
        try kc.setSharedKey(SymmetricKey(size: .bits256), partnershipID: UUID())
        _ = try kc.privateKey()
        _ = try kc.sharedKey(partnershipID: UUID())
    }
}
