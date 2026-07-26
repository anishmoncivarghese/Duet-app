@testable import Duet
import CryptoKit
import Foundation

final class InMemoryKeychain: KeychainStoring, @unchecked Sendable {
    private var privateKeyData: Data?
    private var sharedKeys: [UUID: Data] = [:]
    private let lock = NSLock()

    nonisolated(unsafe) static var lastInstance: InMemoryKeychain?

    init() { Self.lastInstance = self }

    func setPrivateKey(_ key: Curve25519.KeyAgreement.PrivateKey) throws {
        lock.lock(); defer { lock.unlock() }
        privateKeyData = key.rawRepresentation
    }
    func privateKey() throws -> Curve25519.KeyAgreement.PrivateKey {
        lock.lock(); defer { lock.unlock() }
        guard let data = privateKeyData else { throw KeychainStoreError.notFound }
        return try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: data)
    }
    func setSharedKey(_ key: SymmetricKey, partnershipID: UUID) throws {
        lock.lock(); defer { lock.unlock() }
        sharedKeys[partnershipID] = key.withUnsafeBytes { Data($0) }
    }
    func sharedKey(partnershipID: UUID) throws -> SymmetricKey {
        lock.lock(); defer { lock.unlock() }
        guard let data = sharedKeys[partnershipID] else { throw KeychainStoreError.notFound }
        return SymmetricKey(data: data)
    }
    func deleteAll() throws {
        lock.lock(); defer { lock.unlock() }
        privateKeyData = nil; sharedKeys.removeAll()
    }

    static func lastSavedPrivateKey() throws -> Curve25519.KeyAgreement.PrivateKey {
        guard let inst = lastInstance else { throw KeychainStoreError.notFound }
        return try inst.privateKey()
    }
}
