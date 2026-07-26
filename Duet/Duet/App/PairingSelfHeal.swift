import CryptoKit
import Foundation
import SwiftData

/// Repairs a `Partnership` whose `myPublicKey` was lost — the Keychain/CloudKit split
/// where the Curve25519 private key survives in the Keychain but the denormalized public
/// key on the Partnership row goes empty, which strands the user as "paired but every
/// coordinator nil" (Rules/Friction show unpaired, messaging dies). Derives the public key
/// back from the Keychain private key — the same derivation used at pairing time
/// (`PairingCoordinator`: `partnership.myPublicKey = priv.publicKey.rawRepresentation`).
///
/// Note: this does NOT recreate a missing server-side pair-root; if the shared pairing
/// anchor is also gone, an unpair + re-pair is still required. See issues.md 2026-06-07.
enum PairingSelfHeal {
    @MainActor
    static func repairMyPublicKeyIfNeeded(_ p: Partnership?, context: ModelContext) {
        guard let p, p.myPublicKey.isEmpty,
              let priv = try? KeychainStore().privateKey() else { return }
        p.myPublicKey = priv.publicKey.rawRepresentation
        try? context.save()
        NSLog("🔑PAIR self-healed myPublicKey from Keychain private key")
    }
}
