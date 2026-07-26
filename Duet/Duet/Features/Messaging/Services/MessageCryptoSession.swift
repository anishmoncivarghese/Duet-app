import CryptoKit
import Foundation

/// One per active partnership. Derives the shared symmetric key once via X25519 ECDH + HKDF
/// and caches it both in-process and in the shared Keychain (so NSE can decrypt previews).
final class MessageCryptoSession: @unchecked Sendable {
    private let myPrivateKey: Curve25519.KeyAgreement.PrivateKey
    private let partnerPublicKey: Curve25519.KeyAgreement.PublicKey
    private let partnershipID: UUID
    private let keychain: KeychainStoring
    private var cachedKey: SymmetricKey?
    private let lock = NSLock()

    init(
        myPrivateKey: Curve25519.KeyAgreement.PrivateKey,
        partnerPublicKey: Curve25519.KeyAgreement.PublicKey,
        partnershipID: UUID,
        keychain: KeychainStoring
    ) {
        self.myPrivateKey = myPrivateKey
        self.partnerPublicKey = partnerPublicKey
        self.partnershipID = partnershipID
        self.keychain = keychain
    }

    func symmetricKey() throws -> SymmetricKey {
        lock.lock(); defer { lock.unlock() }
        if let cachedKey { return cachedKey }
        let key = try MessageCrypto.deriveSymmetricKey(
            myPrivate: myPrivateKey,
            partnerPublic: partnerPublicKey
        )
        // Best-effort Keychain write — only needed so the NSE can decrypt push previews.
        // If the write fails (iOS 26 iCloud-Keychain item can't be overwritten), main-app
        // messaging continues normally using the in-memory cachedKey.
        try? keychain.setSharedKey(key, partnershipID: partnershipID)
        cachedKey = key
        return key
    }

    func seal(_ plaintext: Data) throws -> (ciphertext: Data, nonce: Data) {
        let key = try symmetricKey()
        return try MessageCrypto.seal(plaintext, using: key)
    }

    func open(ciphertext: Data, nonce: Data) throws -> Data {
        let key = try symmetricKey()
        return try MessageCrypto.open(ciphertext: ciphertext, nonce: nonce, using: key)
    }
}
