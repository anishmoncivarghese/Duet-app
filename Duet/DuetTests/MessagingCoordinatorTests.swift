// Duet/DuetTests/MessagingCoordinatorTests.swift
@testable import Duet
import CryptoKit
import Foundation
import SwiftData
import Testing

private typealias DuetThread = Duet.Thread

@MainActor
struct MessagingCoordinatorTests {
    func makeCoordinator() throws -> (MessagingCoordinator, ModelContext, InMemoryMessagingGateway) {
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: DuetThread.self, Message.self, Reaction.self, Memory.self, Partnership.self,
            configurations: config
        )
        let context = container.mainContext
        let partnership = Partnership()
        partnership.pairingStatusRaw = PairingStatus.active.rawValue
        let myPriv = Curve25519.KeyAgreement.PrivateKey()
        let partnerPriv = Curve25519.KeyAgreement.PrivateKey()
        partnership.myPublicKey = myPriv.publicKey.rawRepresentation
        partnership.partnerPublicKey = partnerPriv.publicKey.rawRepresentation
        context.insert(partnership)
        try context.save()

        let keychain = InMemoryKeychain()
        try keychain.setPrivateKey(myPriv)
        let gateway = InMemoryMessagingGateway()
        let session = MessageCryptoSession(
            myPrivateKey: myPriv,
            partnerPublicKey: partnerPriv.publicKey,
            partnershipID: partnership.id,
            keychain: keychain
        )
        let coord = MessagingCoordinator(
            partnership: partnership,
            myUserRecordName: "_alice",
            myDisplayName: "Alice",
            modelContext: context,
            gateway: gateway,
            cryptoSession: session
        )
        return (coord, context, gateway)
    }

    @Test func sendingTextWritesDecryptablePingToPartnerSlot() async throws {
        // Build the stack inline so we hold the session (to decrypt the ping) + the spy.
        let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: DuetThread.self, Message.self, Reaction.self, Memory.self, Partnership.self,
            configurations: config
        )
        let ctx = container.mainContext
        let partnership = Partnership()
        partnership.pairingStatusRaw = PairingStatus.active.rawValue
        let myPriv = Curve25519.KeyAgreement.PrivateKey()
        let partnerPriv = Curve25519.KeyAgreement.PrivateKey()
        partnership.myPublicKey = myPriv.publicKey.rawRepresentation
        partnership.partnerPublicKey = partnerPriv.publicKey.rawRepresentation
        ctx.insert(partnership); try ctx.save()
        let keychain = InMemoryKeychain()
        try keychain.setPrivateKey(myPriv)
        let session = MessageCryptoSession(
            myPrivateKey: myPriv, partnerPublicKey: partnerPriv.publicKey,
            partnershipID: partnership.id, keychain: keychain
        )
        let spy = SpyMessagePingGateway()
        let coord = MessagingCoordinator(
            partnership: partnership, myUserRecordName: "_alice", myDisplayName: "Alice",
            modelContext: ctx, gateway: InMemoryMessagingGateway(), cryptoSession: session,
            pingGateway: spy
        )

        let thread = try await coord.loadStandaloneThread()
        try await coord.sendText("see you at 6", to: thread)

        let writes = await spy.writes
        #expect(writes.count == 1)
        let (env, slot) = try #require(writes.first)
        #expect(slot.hasPrefix("duet-msgping-"))
        #expect(env.senderDisplayName == "Alice")
        #expect(env.contentKindRaw == "text")
        let ct = try #require(env.ciphertext)
        let nonce = try #require(env.nonce)
        let plain = try session.open(ciphertext: ct, nonce: nonce)
        #expect(String(decoding: plain, as: UTF8.self) == "see you at 6")
    }

    @Test func loadStandaloneCreatesThreadOnFirstCall() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let thread = try await coord.loadStandaloneThread()
        #expect(thread.parentKindRaw == ThreadParentKind.standalone.rawValue)

        let descriptor = FetchDescriptor<DuetThread>()
        let fetched = try ctx.fetch(descriptor)
        #expect(fetched.count == 1)
    }

    @Test func loadStandaloneIsIdempotent() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let a = try await coord.loadStandaloneThread()
        let b = try await coord.loadStandaloneThread()
        #expect(a.id == b.id)

        let fetched = try ctx.fetch(FetchDescriptor<DuetThread>())
        #expect(fetched.count == 1)
    }

    @Test func sendTextEncryptsAndPersists() async throws {
        let (coord, ctx, gw) = try makeCoordinator()
        let thread = try await coord.loadStandaloneThread()
        try await coord.sendText("Did you find the W-2?", to: thread)

        let messages = try ctx.fetch(FetchDescriptor<Message>())
        #expect(messages.count == 1)
        #expect(messages[0].contentKindRaw == "text")
        #expect(messages[0].ciphertext.isEmpty == false)
        #expect(messages[0].nonce.count == 12)

        let decrypted = coord.decryptedText(for: messages[0])
        #expect(decrypted == "Did you find the W-2?")

        let stored = await gw.messages
        #expect(stored.values.first?.threadID == thread.id)
        #expect(stored.values.first?.senderDisplayName == "Alice")
        #expect(stored.values.first?.threadDisplayName == "Just Chat")
    }

    @Test func sendTextGatedWhenPartnerKeyMissing() async throws {
        let (coord, _, _) = try makeCoordinator()
        coord.setPartnerKeyAvailableForTest(false)
        let thread = try await coord.loadStandaloneThread()
        await #expect(throws: MessagingCoordinatorError.partnerKeyUnavailable) {
            try await coord.sendText("hi", to: thread)
        }
    }

    @Test func sendVoiceUploadsEncryptedAssetAndStoresRef() async throws {
        let (coord, ctx, gw) = try makeCoordinator()
        let thread = try await coord.loadStandaloneThread()

        let tmp = FileManager.default.temporaryDirectory.appending(path: "rec-\(UUID()).m4a")
        try Data(repeating: 0xAA, count: 4096).write(to: tmp)
        let waveform = Data((0..<32).map { _ in UInt8.random(in: 0...255) })

        try await coord.sendVoice(fileURL: tmp, durationSeconds: 14.5, waveform: waveform, to: thread)

        let messages = try ctx.fetch(FetchDescriptor<Message>())
        #expect(messages.count == 1)
        #expect(messages[0].contentKindRaw == "voice")
        #expect(messages[0].assetRef != nil)
        #expect(messages[0].assetSize == 4096)

        guard let assetID = messages[0].assetRef else {
            Issue.record("expected assetRef")
            return
        }
        let savedAssets = await gw.assetStore
        #expect(savedAssets[assetID] != nil)
        #expect(savedAssets[assetID] != Data(repeating: 0xAA, count: 4096))
    }

    @Test func sendPhotoUploadsEncryptedAndStoresThumbnail() async throws {
        let (coord, ctx, gw) = try makeCoordinator()
        let thread = try await coord.loadStandaloneThread()

        let imageBytes = Data(repeating: 0xC0, count: 16 * 1024)
        let thumb = Data(repeating: 0x42, count: 256)

        try await coord.sendPhoto(
            imageJPEG: imageBytes,
            thumbnailJPEG: thumb,
            width: 1024, height: 768,
            to: thread
        )

        let messages = try ctx.fetch(FetchDescriptor<Message>())
        #expect(messages[0].contentKindRaw == "photo")
        #expect(messages[0].assetRef != nil)
        #expect(messages[0].assetSize == 16 * 1024)

        let preview = coord.photoPreviewMeta(for: messages[0])
        #expect(preview?.width == 1024)
        #expect(preview?.height == 768)
        #expect(preview?.thumbnailJPEG == thumb)

        let assets = await gw.assetStore
        #expect(!assets.isEmpty)
    }

    @Test func reactAddsReactionAndPushesEnvelope() async throws {
        let (coord, ctx, gw) = try makeCoordinator()
        let thread = try await coord.loadStandaloneThread()
        try await coord.sendText("hello", to: thread)
        guard let message = try ctx.fetch(FetchDescriptor<Message>()).first else {
            Issue.record("expected one message")
            return
        }

        try await coord.react("\u{2764}\u{FE0F}", to: message)
        #expect(message.reactions?.count == 1)
        #expect(message.reactions?.first?.emoji == "\u{2764}\u{FE0F}")

        let stored = await gw.reactions
        #expect(stored.values.contains(where: { $0.emoji == "\u{2764}\u{FE0F}" }))
    }

    @Test func reactSecondTimeRemovesPriorReaction() async throws {
        let (coord, ctx, gw) = try makeCoordinator()
        let thread = try await coord.loadStandaloneThread()
        try await coord.sendText("hello", to: thread)
        guard let message = try ctx.fetch(FetchDescriptor<Message>()).first else {
            Issue.record("expected one message")
            return
        }

        try await coord.react("\u{2764}\u{FE0F}", to: message)
        try await coord.react("\u{2764}\u{FE0F}", to: message)
        #expect(message.reactions?.isEmpty == true)
        // Removal is local-only in v1 (append-only gateway model) — verify gateway was NOT called with a delete
        let storedReactions = await gw.reactions
        #expect(storedReactions.values.contains(where: { $0.emoji == "\u{2764}\u{FE0F}" }),
                "removed reaction must still be in gateway (append-only, no remote delete in v1)")
    }

    @Test func loadAssetReturnsDecryptedFileURL() async throws {
        let (coord, ctx, _) = try makeCoordinator()
        let thread = try await coord.loadStandaloneThread()
        let voiceURL = FileManager.default.temporaryDirectory.appending(path: "v-\(UUID()).m4a")
        let payload = Data(repeating: 0x55, count: 2048)
        try payload.write(to: voiceURL)
        try await coord.sendVoice(
            fileURL: voiceURL, durationSeconds: 4.0,
            waveform: Data(repeating: 0, count: 32), to: thread
        )

        guard let message = try ctx.fetch(FetchDescriptor<Message>()).first else {
            Issue.record("expected one message")
            return
        }
        let decryptedURL = try await coord.loadAsset(for: message)
        #expect(try Data(contentsOf: decryptedURL) == payload)
    }

    @Test func handleIncomingZoneChangeMaterializesRemoteMessage() async throws {
        let (coord, ctx, gw) = try makeCoordinator()
        let thread = try await coord.loadStandaloneThread()

        let partnerMessage = MessageEnvelope(
            id: UUID(), threadID: thread.id,
            senderUserRecordName: "_bob",
            senderDisplayName: "Bob", threadDisplayName: "Just Chat",
            sentAt: Date(),
            contentKindRaw: "text",
            ciphertext: Data([0x99]), nonce: Data(repeating: 0, count: 12),
            assetRef: nil, assetSize: nil
        )
        try await gw.saveMessage(partnerMessage)

        await coord.handleIncomingZoneChange()

        let messages = try ctx.fetch(FetchDescriptor<Message>())
        #expect(messages.contains(where: { $0.id == partnerMessage.id }))
    }

    @Test func createMemoryProducesMemoryAndThread() async throws {
        let (coord, ctx, gw) = try makeCoordinator()
        let memory = try await coord.createMemory(title: "Trip to Portland")
        #expect(memory.title == "Trip to Portland")
        #expect(memory.thread != nil)
        #expect(memory.thread?.parentKindRaw == ThreadParentKind.memory.rawValue)
        #expect(memory.thread?.parentID == memory.id)

        let memories = try ctx.fetch(FetchDescriptor<Memory>())
        let threads = try ctx.fetch(FetchDescriptor<DuetThread>())
        #expect(memories.count == 1)
        #expect(threads.count == 1)

        let storedMemories = await gw.memories
        let storedThreads = await gw.threads
        #expect(storedMemories[memory.id]?.title == "Trip to Portland")
        if let threadID = memory.thread?.id {
            #expect(storedThreads[threadID] != nil)
        }
    }
}
