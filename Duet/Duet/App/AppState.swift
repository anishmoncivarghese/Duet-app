import Foundation
import Observation
import SwiftData
import SwiftUI

private let kHasCompletedOnboarding = "com.anishvarghese.Duet.hasCompletedOnboarding"
private let kHasDismissedPairingBanner = "com.anishvarghese.Duet.hasDismissedPairingBanner"
private let kDisplayName = "com.anishvarghese.Duet.displayName"
private let kAppearanceMode = "com.anishvarghese.Duet.appearanceMode"

/// User's light/dark preference. Default `.system` follows the phone setting.
enum AppearanceMode: String, CaseIterable, Sendable {
    case system, light, dark
    var label: String {
        switch self {
        case .system: return "System"
        case .light:  return "Light"
        case .dark:   return "Dark"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }
}

enum RootRoute: Equatable {
    case onboarding
    case iCloudGate(ICloudReadiness)
    case bootstrapping
    case tabs

    static func decide(hasCompletedOnboarding: Bool, iCloud: ICloudReadiness, hasPartnership: Bool) -> RootRoute {
        if !hasCompletedOnboarding { return .onboarding }
        if iCloud != .ready { return .iCloudGate(iCloud) }
        if !hasPartnership { return .bootstrapping }
        return .tabs
    }
}

/// What pairing UI a feature should show — derived ONLY from instant local
/// signals (the persisted `PartnershipSnapshot` + local `Partnership.pairingStatus`),
/// independent of whether a feature coordinator has finished building. This is
/// the fix for the "unpaired flash": features must gate their full-screen pairing
/// prompt on this, NOT on `coordinator == nil` (which stays nil for seconds while
/// CloudKit/keys sync at launch).
enum PairingDisplayState: Equatable, Sendable {
    case onboarding   // first run not finished
    case solo         // genuinely no partner
    case paired       // paired (or optimistically paired / pairing in progress)
    case unpaired     // explicitly unpaired (only via user `unpair()`)
}

@Observable
@MainActor
final class AppState {
    var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: kHasCompletedOnboarding) }
    }
    var hasDismissedPairingBanner: Bool {
        didSet { UserDefaults.standard.set(hasDismissedPairingBanner, forKey: kHasDismissedPairingBanner) }
    }
    var displayName: String {
        didSet { UserDefaults.standard.set(displayName, forKey: kDisplayName) }
    }
    /// Light/Dark/System preference (Settings → You → Appearance). Drives the
    /// root `.preferredColorScheme`. Default `.system`.
    var appearanceMode: AppearanceMode {
        didSet { UserDefaults.standard.set(appearanceMode.rawValue, forKey: kAppearanceMode) }
    }
    var iCloud: ICloudStatus
    var partnership: Partnership?

    /// Seeded once at launch from the persisted pairing snapshot (UserDefaults,
    /// synchronous). True ⇒ this device was paired last session, so we can render
    /// as paired on the very first frame — before `partnership` is fetched from
    /// SwiftData and before any coordinator builds. False for a never-paired user,
    /// so we never flash a paired screen at startup.
    let wasPairedAtLaunch: Bool

    init(iCloud: ICloudStatus? = nil, partnership: Partnership? = nil) {
        self.hasCompletedOnboarding = UserDefaults.standard.bool(forKey: kHasCompletedOnboarding)
        self.hasDismissedPairingBanner = UserDefaults.standard.bool(forKey: kHasDismissedPairingBanner)
        self.displayName = UserDefaults.standard.string(forKey: kDisplayName) ?? ""
        self.appearanceMode = AppearanceMode(rawValue: UserDefaults.standard.string(forKey: kAppearanceMode) ?? "") ?? .system
        self.iCloud = iCloud ?? ICloudStatus()
        self.partnership = partnership
        self.wasPairedAtLaunch = PartnershipSnapshot.load() != nil
    }

    var isSolo: Bool { partnership?.pairingStatus == .solo }

    var route: RootRoute {
        RootRoute.decide(
            hasCompletedOnboarding: hasCompletedOnboarding,
            iCloud: iCloud.readiness,
            hasPartnership: partnership != nil
        )
    }

    /// Single source of truth for which pairing UI a feature should show. See
    /// `PairingDisplayState`. Coordinator readiness is deliberately NOT consulted.
    var pairingDisplayState: PairingDisplayState {
        if !hasCompletedOnboarding { return .onboarding }
        guard let status = partnership?.pairingStatus else {
            // Partnership row not loaded yet (first frames / offline / SwiftData
            // wipe). Trust the snapshot so we don't flash in either direction.
            return wasPairedAtLaunch ? .paired : .solo
        }
        switch status {
        case .active, .pending, .migrating: return .paired
        case .solo:                         return .solo
        case .unpaired:                     return .unpaired
        }
    }

    /// Show paired feature content (vs. the pairing prompt). True while paired or
    /// optimistically paired or mid-handshake — false only for genuinely solo /
    /// unpaired / onboarding. A paired-but-still-syncing feature shows its normal
    /// screen (with a loading state), never the prompt.
    var shouldShowPairedUI: Bool { pairingDisplayState == .paired }

    /// Ensures a Partnership exists in the modelContext, and reflects the user's
    /// current onboarding-typed name in `partnerADisplayName`.
    ///
    /// Behavior:
    /// - **No Partnership exists:** insert a solo Partnership with `partnerADisplayName`
    ///   set from the trimmed `displayName` (or nil if empty).
    /// - **Partnership exists (likely rehydrated from CloudKit) AND not yet paired:**
    ///   refresh `partnerADisplayName` to the trimmed `displayName` if non-empty.
    ///   The user just told us their name; current intent wins over stale data
    ///   from a previous build/session. Empty `displayName` is a no-op (won't clobber).
    /// - **Partnership exists AND is `.active`:** never modify. Already-paired data
    ///   is sacred; renames go through the explicit Edit my display name flow.
    ///
    /// - Parameter displayName: User's typed onboarding name. Default empty.
    static func ensurePartnership(in context: ModelContext, displayName: String = "") {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = try? context.fetch(FetchDescriptor<Partnership>())
        if let partnership = existing?.first {
            // Already paired: don't touch anything — renames go through Edit my display name.
            guard partnership.pairingStatus != .active else { return }
            // Not yet paired: refresh partnerADisplayName if the user typed a name so their
            // current intent wins over stale rehydrated data from a prior session.
            if !trimmed.isEmpty {
                partnership.partnerADisplayName = trimmed
                try? context.save()
            }
            return
        }
        let partnership = Partnership(
            partnerADisplayName: trimmed.isEmpty ? nil : trimmed,
            pairingStatus: .solo
        )
        context.insert(partnership)
        try? context.save()
    }
}
