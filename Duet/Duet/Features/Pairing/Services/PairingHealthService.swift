import CryptoKit
import Foundation
import SwiftData

/// Result of the LOCAL-ONLY pairing health pass. Cloud recovery (PairingLink, re-link)
/// is Plan B; this tier never touches the network.
enum LocalPairingHealth: Equatable {
    case notPaired                 // no active partnership locally or in snapshot
    case healthy                   // all local legs present (possibly after a repair)
    case incompleteNeedsCloud      // a leg is missing that local state can't restore
}

enum PairingHealthService {
    /// Runs the cheap local tier: dedup/rehydrate, derive myPublicKey from the Keychain,
    /// patch missing partner fields from the snapshot, then classify. ONLY adds local data
    /// — never deletes partner data. Safe to call on every launch/foreground.
    @MainActor
    @discardableResult
    static func runLocalChecks(context: ModelContext, keychain: KeychainStoring = KeychainStore()) -> LocalPairingHealth {
        PartnershipSnapshot.deduplicateAndRehydrate(context: context)
        guard let p = (try? context.fetch(FetchDescriptor<Partnership>()))?.first,
              p.pairingStatus == .active else {
            return PartnershipSnapshot.load() == nil ? .notPaired : .incompleteNeedsCloud
        }
        if p.myPublicKey.isEmpty, let priv = try? keychain.privateKey() {
            p.myPublicKey = priv.publicKey.rawRepresentation
            try? context.save()
        }
        PartnershipSnapshot.load()?.patchMissingFields(into: p, context: context)
        let keychainKeyPresent = (try? keychain.privateKey()) != nil
        if !p.myPublicKey.isEmpty, p.partnerPublicKey != nil, keychainKeyPresent {
            PartnershipSnapshot.save(p)
            return .healthy
        }
        return .incompleteNeedsCloud
    }
}
