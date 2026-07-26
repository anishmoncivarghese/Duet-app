import CryptoKit
@testable import Duet
import Foundation
import Testing

struct MessageNotificationBuilderTests {
    private let me = "me-user-record"
    private let partner = "partner-user-record"

    /// A sealed text payload plus the key needed to open it.
    private struct Sealed {
        let key: SymmetricKey
        let ciphertext: Data
        let nonce: Data
    }

    private func envelope(
        sender: String,
        kind: MessageContentKind,
        ciphertext: Data = Data(),
        nonce: Data = Data(),
        senderName: String = "Teenu"
    ) -> MessageEnvelope {
        MessageEnvelope(
            id: UUID(),
            threadID: UUID(),
            senderUserRecordName: sender,
            senderDisplayName: senderName,
            threadDisplayName: "Just Chat",
            sentAt: Date(),
            contentKindRaw: kind.rawValue,
            ciphertext: ciphertext,
            nonce: nonce,
            assetRef: nil,
            assetSize: nil
        )
    }

    private func sealedText(_ text: String) throws -> Sealed {
        let a = MessageCrypto.generateKeypair()
        let b = MessageCrypto.generateKeypair()
        let key = try MessageCrypto.deriveSymmetricKey(myPrivate: a, partnerPublic: b.publicKey)
        let (ct, nonce) = try MessageCrypto.seal(Data(text.utf8), using: key)
        return Sealed(key: key, ciphertext: ct, nonce: nonce)
    }

    @Test func partnerTextMessage_decryptsIntoNotification() throws {
        let sealed = try sealedText("see you at 6")
        let env = envelope(sender: partner, kind: .text, ciphertext: sealed.ciphertext, nonce: sealed.nonce)

        let pending = MessageNotificationBuilder.build(
            from: env, myUserRecordName: me,
            decrypt: { try MessageCrypto.open(ciphertext: $0, nonce: $1, using: sealed.key) }
        )

        #expect(pending?.title == "Teenu")
        #expect(pending?.body == "see you at 6")
        #expect(pending?.threadID == env.threadID)
    }

    @Test func ownMessage_isSuppressed() throws {
        let sealed = try sealedText("echo of my own message")
        let env = envelope(sender: me, kind: .text, ciphertext: sealed.ciphertext, nonce: sealed.nonce)

        let pending = MessageNotificationBuilder.build(
            from: env, myUserRecordName: me,
            decrypt: { try MessageCrypto.open(ciphertext: $0, nonce: $1, using: sealed.key) }
        )

        #expect(pending == nil)
    }

    @Test func undecryptableText_isSuppressed() throws {
        let sealed = try sealedText("secret")
        let wrong = try sealedText("other").key   // wrong key → open() throws
        let env = envelope(sender: partner, kind: .text, ciphertext: sealed.ciphertext, nonce: sealed.nonce)

        let pending = MessageNotificationBuilder.build(
            from: env, myUserRecordName: me,
            decrypt: { try MessageCrypto.open(ciphertext: $0, nonce: $1, using: wrong) }
        )

        #expect(pending == nil)
    }

    @Test func voiceAndPhoto_usePlaceholders() {
        let voice = MessageNotificationBuilder.build(
            from: envelope(sender: partner, kind: .voice),
            myUserRecordName: me, decrypt: { _, _ in Data() }
        )
        let photo = MessageNotificationBuilder.build(
            from: envelope(sender: partner, kind: .photo),
            myUserRecordName: me, decrypt: { _, _ in Data() }
        )

        #expect(voice?.body == "🎙 Voice note")
        #expect(photo?.body == "📷 Photo")
    }

    @Test func emptySenderName_fallsBackToGenericTitle() throws {
        let sealed = try sealedText("hi")
        let env = envelope(sender: partner, kind: .text, ciphertext: sealed.ciphertext, nonce: sealed.nonce, senderName: "")

        let pending = MessageNotificationBuilder.build(
            from: env, myUserRecordName: me,
            decrypt: { try MessageCrypto.open(ciphertext: $0, nonce: $1, using: sealed.key) }
        )

        #expect(pending?.title == "New message")
    }
}
