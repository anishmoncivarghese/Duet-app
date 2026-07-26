import CryptoKit
import Foundation

enum MessageCrypto {
    /// Generates a fresh long-term X25519 (Curve25519) keypair.
    static func generateKeypair() -> Curve25519.KeyAgreement.PrivateKey {
        Curve25519.KeyAgreement.PrivateKey()
    }

    /// Derives a stable 32-byte symmetric key for a partnership via X25519 ECDH + HKDF-SHA256.
    /// Both sides compute the same key.
    static func deriveSymmetricKey(
        myPrivate: Curve25519.KeyAgreement.PrivateKey,
        partnerPublic: Curve25519.KeyAgreement.PublicKey
    ) throws -> SymmetricKey {
        let shared = try myPrivate.sharedSecretFromKeyAgreement(with: partnerPublic)
        return shared.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: Data("duet.messaging.v1".utf8),
            sharedInfo: Data(),
            outputByteCount: 32
        )
    }

    /// Seals `plaintext` using ChaChaPoly. Returns (ciphertext+tag, nonce).
    static func seal(_ plaintext: Data, using key: SymmetricKey) throws -> (ciphertext: Data, nonce: Data) {
        let sealed = try ChaChaPoly.seal(plaintext, using: key)
        return (sealed.ciphertext + sealed.tag, Data(sealed.nonce))
    }

    /// Opens a sealed-box. `ciphertext` is the (body || 16-byte tag) blob produced by `seal`.
    static func open(ciphertext: Data, nonce: Data, using key: SymmetricKey) throws -> Data {
        guard ciphertext.count >= 16 else { throw MessageCryptoError.malformed }
        let nonceObj = try ChaChaPoly.Nonce(data: nonce)
        let tag = ciphertext.suffix(16)
        let body = ciphertext.prefix(ciphertext.count - 16)
        let sealed = try ChaChaPoly.SealedBox(nonce: nonceObj, ciphertext: body, tag: tag)
        return try ChaChaPoly.open(sealed, using: key)
    }
}

enum MessageCryptoError: Error { case malformed }
