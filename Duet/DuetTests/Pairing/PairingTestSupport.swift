@testable import Duet
import CryptoKit
import Foundation
import SwiftData

/// Fresh in-memory container per call — mirrors the proven PairingCoordinatorTests /
/// PartnershipModelTests pattern (each registers `Partnership` per-test and they coexist),
/// avoiding a global-singleton brk #1 overlap. `Message`/`Expense` are unique to these tests.
@MainActor
func makePairingContext() throws -> ModelContext {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: Partnership.self, Message.self, Expense.self, configurations: config)
    return ModelContext(container)
}

/// In-memory keychain double for the health service's myPublicKey-derivation path.
final class FakeKeychain: KeychainStoring, @unchecked Sendable {
    private var priv: Curve25519.KeyAgreement.PrivateKey?
    private var shared: SymmetricKey?
    init(privateKey: Curve25519.KeyAgreement.PrivateKey? = nil) { self.priv = privateKey }
    func setPrivateKey(_ key: Curve25519.KeyAgreement.PrivateKey) throws { priv = key }
    func privateKey() throws -> Curve25519.KeyAgreement.PrivateKey {
        guard let priv else { throw KeychainStoreError.notFound }; return priv
    }
    func setSharedKey(_ key: SymmetricKey, partnershipID: UUID) throws { shared = key }
    func sharedKey(partnershipID: UUID) throws -> SymmetricKey {
        guard let shared else { throw KeychainStoreError.notFound }; return shared
    }
    func deleteAll() throws { priv = nil; shared = nil }
}
